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
