##############
#  DynamoDB  #
##############

resource "aws_dynamodb_table" "tasks" {
  name         = var.tasks_table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "user_id"
  range_key    = "task_id"

  attribute {
    name = "user_id"
    type = "S"
  }

  attribute {
    name = "task_id"
    type = "S"
  }
}

resource "aws_dynamodb_table" "task_order" {
  name         = var.order_table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "user_id"

  attribute {
    name = "user_id"
    type = "S"
  }
}

variable "tasks_table_name" {
  description = "Name of the DynamoDB tasks table"
  type        = string
  default     = "tasks"
}

variable "order_table_name" {
  description = "Name of the DynamoDB task_order table"
  type        = string
  default     = "task_order"
}

################
#  API Gatway  #
################

variable "lambda_function_arn" {
  description = "ARN of the lambda function"
  type = string
}

resource "aws_apigatewayv2_api" "this" {
  name          = "reviz-api"
  protocol_type = "HTTP"
  target        = var.lambda_function_arn
}

resource "aws_lambda_permission" "apigw" {
  action        = "lambda:InvokeFunction"
  function_name = var.lambda_function_arn
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.this.execution_arn}/*/*"
}

output "api_url" {
  description = "API endpoint URL"
  value       = aws_apigatewayv2_api.this.api_endpoint
}
