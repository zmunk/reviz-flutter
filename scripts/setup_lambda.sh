#!/bin/bash

# --- Usage ---

usage="$0 [--recreate-role]"

# --- configure ---

role_name=reviz-lambda-function-role
function_name=reviz-lambda-function

# ---

mkdir -p .cache
rm -rf .cache/lambda/
mkdir -p .cache/lambda/

# --- copy files ---

cp lambda/lambda_function.py .cache/lambda/lambda_function.py

# --- create zip file ---

(
  cd .cache/lambda/
  zip -r ../function.zip .
)

# --- Utility functions ---

# usage: jpath "<json>" 'key1.key2'
function jpath {
  echo $1 | nu --stdin -c "from json | get $2"
}

##############
#  IAM Role  #
##############

function delete-role {

  role_policies=$(aws iam list-attached-role-policies --role-name $role_name 2>/dev/null)
  if [ $? != 254 ]; then
    jpath "$role_policies" 'AttachedPolicies.PolicyArn | to text' | while read -r policy_arn; do
      aws iam detach-role-policy --role-name reviz-lambda-function-role --policy-arn $policy_arn
    done
  fi

  aws iam delete-role --role-name $role_name 2>/dev/null

  rm -f .cache/trust-policy.json.sha
}

# --- DEBUGGING ---
# delete-role
# exit
# ---

function get-role {
  role_info=$(aws iam get-role --role-name $role_name 2>/dev/null)
  if [ $? = 254 ]; then
    return 1 # role doesn't exist
  else
    return 0
  fi
}

function attach-execution-role {
  aws iam attach-role-policy \
    --role-name $role_name \
    --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole \
    2>/dev/null
}

if ! get-role; then
  echo "role doesn't exist. creating..."

  role_info=$(
    aws iam create-role \
    --role-name $role_name \
    --assume-role-policy-document file://lambda/trust-policy.json
  )

  shasum < lambda/trust-policy.json > .cache/trust-policy.json.sha

  # attach execution role
  aws iam attach-role-policy \
    --role-name $role_name \
    --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole

fi

if [[ ! -f .cache/trust-policy.json.sha || ! "$(shasum < lambda/trust-policy.json)" = "$(cat .cache/trust-policy.json.sha)" ]];  then
  echo "Updating trust policy"
  aws iam update-assume-role-policy \
    --role-name $role_name \
    --policy-document file://lambda/trust-policy.json

  shasum < lambda/trust-policy.json > .cache/trust-policy.json.sha
fi

get-role # DEBUGGING

role_arn=$(jpath "$role_info" 'Role.Arn')

echo "role_arn: $role_arn"

#####################
#  Lambda Function  #
#####################

function get-function {
  function_info=$(aws lambda get-function --function-name $function_name 2>/dev/null)
  if [ $? = 254 ]; then
    return 1 # role doesn't exist
  else
    return 0
  fi
}

if ! get-function; then
  echo "function doesn't exist. creating..."

  aws lambda create-function \
    --function-name $function_name \
    --runtime python3.12 \
    --role $role_arn \
    --handler lambda_function.lambda_handler \
    --zip-file fileb://.cache/function.zip \
    --timeout 900 \
    --memory-size 512
else

  echo "updating function..."

  function_info=$(
    aws lambda update-function-code \
      --function-name $function_name \
      --zip-file fileb://.cache/function.zip
  )
fi

echo "Done"

log_group=$(jpath "$function_info" 'LoggingConfig.LogGroup')

echo "
to invoke:
  aws lambda invoke --function-name $function_name .cache/invoke-output
to view logs:
  uv run --with zmunk-awslogs -m awslogs $log_group
"
#
