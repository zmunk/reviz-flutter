# To do

- deploy application

# reviz

A flutter app to keep track of how many days has passed since you last performed a task.

![screenshot](screenshot.jpg)

## Running the app

    flutter pub get
    flutter run

## Auto-reloading

    mise run watch

Any time a file in lib/ is modified, hot reload will happen automatically.

## Web

    mise run watch --web

## Test server

    mise set -E local JWT_TOKEN=...
    uv run main.py $JWT_TOKEN

## Lambda function

Create permissions policy file (lambda/permissions-policy.json)
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": "dynamodb:*",
      "Resource": [
        "arn:aws:dynamodb:us-east-1:<account-id>:table/tasks",
        "arn:aws:dynamodb:us-east-1:<account-id>:table/task_order"
      ]
    }
  ]
}
```

Create (lambda/config.local.toml)
```toml
[env]
JWT_SECRET = "..."
GOOGLE_CLIENT_ID = "..."
```

Deploy

    lambda deploy

Invoke function

    lambda invoke

View logs

    lambda logs

Delete function

    lambda delete-role
    lambda delete-function

## Terraform

Infrastructure:
    - Backend: DynamoDB tables, API Gateway
    - Front-end: S3 bucket, CloudFront

First, create lambda function: `lambda deploy`

Then get lambda function ARN: `lambda get-arn`

Add the value to `terraform/terraform.tfvars`:
```terraform
lambda_function_arn = "arn:aws:lambda:us-east-1:276983942927:function:reviz-lambda-function"
```

Create certificate:

    mise run tf apply -target=aws_acm_certificate.this

Then create CNAME record in SquareSpace with output values.

    mise run tf output acm_validation_cname_record

https://account.squarespace.com/domains/managed/zmunk.dev/dns/dns-settings

E.g.:

    Host: _78f9daff5427d97487f7aaddb946cb74.reviz
    Type: CNAME
    Priority: -
    TTL: 30 mins
    Data: _c44dd4f24f4abfa80e0bbe8b152b832b.jkddzztszm.acm-validations.aws

Create remaining resources:

    mise run tf apply

Add CNAME record in squarespace. E.g.:

    Host: reviz
    Type: CNAME
    TTL: 30 mins
    Data: d3cmz08cz0lqkw.cloudfront.net

## Testing the API

Get idToken from the flutter logs (value of "credential").

Login

    xh POST $API_URL/auth/session idToken=ey... --session=local

Check session

    xh GET $API_URL/auth/session --session=local

## Deploying front-end

    mise run frontend:deploy

