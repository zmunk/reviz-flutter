#!/bin/bash

# --- Required tools ---

command -v aws > /dev/null || { echo "aws is not installed"; exit 1; }
command -v shasum > /dev/null || { echo "shasum is not installed"; exit 1; }
command -v dasel > /dev/null || { echo "dasel is not installed"; exit 1; }
command -v nu > /dev/null || { echo "nu is not installed"; exit 1; }
command -v uv > /dev/null || { echo "uv is not installed"; exit 1; }

###############
#  Utilities  #
###############

if [ ! -f lambda/config.toml ]; then
  echo "File not found: lambda/config.toml" >&2
  exit 1
fi

config_json=$(dasel < lambda/config.toml -i toml -o json) || exit 1

# usage: role_name=$(get-config-value role_name) || exit 1
function get-config-value {
  local output
  output=$(
    echo "$config_json" | nu --stdin -c "from json | try { get \"$1\" } catch { |err| print '\"$1\"'; exit 1 } | to text"
  )
  case $? in
    0)
      echo "$output"
      return 0
      ;;
    *)
      echo "Key not found in config.toml: $output" >&2
      return 1
      ;;
  esac

}

# usage: jpath "<json>" 'key1.key2'
function jpath {
  echo $1 | nu --stdin -c "from json | get $2 | to text"
}

###############

# --- Parse arguments ---

usage="""\
Usage: $0 <command>

Commands:
  deploy             create or update lambda function
  delete-role        delete lambda function iam role
  invoke             invoke lambda function
  logs [since]       view lambda function logs. Since: '5m', '1h', etc.
  delete-function    delete lambda function
"""

COMMAND="$1"
case "$COMMAND" in
  deploy|delete-role|invoke|logs|delete-function) ;; # valid
  *) echo "$usage"; exit 1 ;;
esac

# --- Get config values ---

cache=$(get-config-value cache_folder) || exit 1
role_name=$(get-config-value role_name) || exit 1
trust_policy_file=$(get-config-value role_trust_policy_file) || exit 1

case "$COMMAND" in
  deploy|invoke|delete-function)
    function_name=$(get-config-value function_name) || exit 1
    ;;
esac

if [ "$COMMAND" = "deploy" ]; then
  package_files=$(get-config-value package_files) || exit 1
  python_version=$(get-config-value python_version) || exit 1
fi

# --- Setup cache folder ---

mkdir -p $cache

##########################
#  Command: delete-role  #
##########################

if [ "$COMMAND" = "delete-role" ]; then
  role_policies=$(aws iam list-attached-role-policies --role-name $role_name 2>/dev/null)
  if [ $? != 254 ]; then
    policy_arns=$(jpath "$role_policies" 'AttachedPolicies.PolicyArn')
    for policy_arn in $policy_arns; do
      echo "Detaching policy: $policy_arn" >&2
      aws iam detach-role-policy --role-name $role_name --policy-arn $policy_arn
    done
  fi

  echo "Deleting role: $role_name" >&2
  aws iam delete-role --role-name $role_name 2>/dev/null
  if [ $? = 254 ]; then
    echo "Role not found" >&2
    exit 1
  fi

  rm -f $cache/$trust_policy_file.sha

  exit
fi

#####################
#  Command: invoke  #
#####################

if [ "$COMMAND" = "invoke" ]; then
  aws lambda invoke --function-name $function_name /dev/null
  exit
fi

###################
#  Command: logs  #
###################

if [ "$COMMAND" = "logs" ]; then

  if [ ! -f $cache/lambda_function_log_group ]; then
    echo "File doesn't exist: $cache/lambda_function_log_group" >&2
    exit 1
  fi

  SINCE="${@:2}"

  uv run --with zmunk-awslogs -m awslogs $(cat $cache/lambda_function_log_group) $SINCE

  exit
fi

##############################
#  Command: delete-function  #
##############################

if [ "$COMMAND" = "delete-function" ]; then
  aws lambda delete-function --function-name $function_name
  exit
fi

#####################
#  Command: deploy  #
#####################

if [ "$COMMAND" != "deploy" ]; then
  echo "Unhandled command: $COMMAND" >&2
  exit 1
fi

###  IAM Role  ###

function get-role {
  role_info=$(aws iam get-role --role-name $role_name 2>/dev/null)
  if [ $? = 254 ]; then
    return 1 # role doesn't exist
  else
    return 0
  fi
}

function update-trust-policy-sha {
  shasum < lambda/$trust_policy_file > $cache/$trust_policy_file.sha
}

trust_policy_modified=false
if [ ! -f $cache/$trust_policy_file.sha ]; then
  trust_policy_modified=true # sha file doesn't exist
elif [ "$(shasum < lambda/$trust_policy_file)" != "$(cat $cache/$trust_policy_file.sha)" ]; then
  trust_policy_modified=true # sha doesn't match
fi

if ! get-role; then
  echo "Role doesn't exist. Creating..." >&2

  role_info=$(
    aws iam create-role \
      --role-name $role_name \
      --assume-role-policy-document file://lambda/$trust_policy_file
  )

  update-trust-policy-sha

  output=$(
    aws iam attach-role-policy \
    --role-name $role_name \
    --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole \
    2>/dev/null
  )
  if [ $? != 0 ]; then
    echo "Command: aws iam attach-role-policy" >&2
    echo "$output" >&2
    exit 1
  fi
fi

if $trust_policy_modified; then
  echo "Updating trust policy" >&2

  aws iam update-assume-role-policy \
    --role-name $role_name \
    --policy-document file://lambda/$trust_policy_file

  update-trust-policy-sha
fi

role_arn=$(jpath "$role_info" 'Role.Arn')

###  Lambda Function  ###

function get-function {
  function_info=$(aws lambda get-function --function-name $function_name 2>/dev/null)
  if [ $? = 254 ]; then
    return 1 # function doesn't exist
  else
    return 0
  fi
}

# Compute aggregate sha of all package files, and any configuration
function get-package-sha {
  local contents=""
  for file in $package_files; do
    contents+="$(cat lambda/$file)"$'\n'
  done
  contents+="$function_name"$'\n'
  contents+="$python_version"$'\n'
  echo "$contents" | shasum
}

# -- Check if any files have been modified

package_sha="$(get-package-sha)"

lambda_files_modified=false
if [ ! -f $cache/lambda-package.sha ]; then
  lambda_files_modified=true # sha file doesn't exist
elif [ "$package_sha" != "$(cat $cache/lambda-package.sha)" ]; then
  lambda_files_modified=true # sha doesn't match
fi

if ! $lambda_files_modified; then
  echo "No files or configuration has been modified." >&2
  echo "If this is a mistake, remove the sha file and rerun the deployment: $cache/lambda-package.sha" >&2
  exit 1
fi

# --- Clear lambda package cache folder

rm -rf $cache/lambda/
mkdir -p $cache/lambda/

# --- Copy files into lambda package folder ---

for file in $package_files; do
  cp lambda/$file $cache/lambda/ || exit 1
done

# --- Create zip file ---

(
  cd $cache/lambda/
  zip -r ../function.zip . >/dev/null
)

if ! get-function; then
  echo "Function doesn't exist. Creating..." >&2

  function_info=$(
    aws lambda create-function \
      --function-name $function_name \
      --runtime $python_version \ # e.g. python3.12
      --role $role_arn \
      --handler lambda_function.lambda_handler \
      --zip-file fileb://$cache/function.zip
  )

else

  echo "Updating function..." >&2

  function_info=$(
    aws lambda update-function-code \
      --function-name $function_name \
      --zip-file fileb://$cache/function.zip
    )
fi

# Update lambda package sha
echo "$package_sha" > $cache/lambda-package.sha

echo "Deployment complete." >&2

jpath "$function_info" 'LoggingConfig.LogGroup' > $cache/lambda_function_log_group

echo "
To invoke:

  $0 invoke

To view logs:

  $0 logs [10m]

" >&2
