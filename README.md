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

Infrastructure: dynamodb tables and api gateway

First, create lambda function: `lambda deploy`

Then get lambda function ARN: `lambda get-arn`

Add the value to `terraform/terraform.tfvars`:
```terraform
lambda_function_arn = "arn:aws:lambda:us-east-1:276983942927:function:reviz-lambda-function"
```

Then deploy terraform: `mise run tf:apply`


