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

#################
#  API Gateway  #
#################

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

#####################
#  S3 & CloudFront  #
#####################

resource "aws_s3_bucket" "this" {
  force_destroy = false
}

# Block public access to the S3 bucket directly - we'll use CloudFront instead
resource "aws_s3_bucket_public_access_block" "this" {
  bucket = aws_s3_bucket.this.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_policy" "this" {
  bucket = aws_s3_bucket.this.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "cloudfront.amazonaws.com"
        }
        Action   = "s3:GetObject"
        Resource = "${aws_s3_bucket.this.arn}/*"
        Condition = {
          StringEquals = {
            "AWS:SourceArn" = aws_cloudfront_distribution.this.arn
          }
        }
      }
    ]
  })
}

resource "aws_acm_certificate" "this" {
  # provider          = aws.us_east_1
  domain_name       = "reviz.zmunk.dev"
  validation_method = "DNS"

  lifecycle {
    # Create new certificate before destroying the old one. This prevents
    # downtime and dependency conflicts when updating certificates that are
    # referenced by other resources (CloudFront, ALB, etc.). Without this,
    # Terraform would try to delete the certificate first, which would fail if
    # it's still attached to active resources.
    create_before_destroy = true
  }
}

# Certificate validation resource
# -------------------------------
# This resource waits for the SSL certificate to be validated and issued by
# AWS. The certificate starts in "PENDING_VALIDATION" status after creation.
# You must manually add the DNS validation records to your DNS provider
# (SquareSpace). This resource polls AWS ACM until the status changes to
# "ISSUED". Other resources (like CloudFront) should depend on this to ensure
# they only use fully validated certificates.
resource "aws_acm_certificate_validation" "this" {
  # provider        = aws.us_east_1
  certificate_arn = aws_acm_certificate.this.arn

  timeouts {
    # Wait up to 15 minutes for certificate validation to complete. Default is
    # 5 minutes, but DNS propagation + manual steps can take longer. This
    # provides a buffer for adding CNAME records and DNS propagation.
    create = "15m"
  }
}

resource "aws_cloudfront_origin_access_control" "this" {
  name                              = "reviz-zmunk-dev-oac"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# CloudFront distribution configuration
# -------------------------------------
# Before creating this resource, run `tf apply -target=aws_acm_certificate.this`,
# then create CNAME record in SquareSpace with acm_validation_cname_record
# output values, and finally run `tf apply`.
#
# E.g.
# `tf output`
#   acm_validation_cname_record = {
#     "domain_name" = "websockets.zmunk.dev"
#     "resource_record_name" = "_20dd7cccfd82142c50b08a934110dfe9.websockets.zmunk.dev."
#     "resource_record_type" = "CNAME"
#     "resource_record_value" = "_00d704c3c15d028c20a6d241e544cac4.xlfgrmvvlj.acm-validations.aws."
#   }
# SquareSpace record:
#   Host: _20dd7cccfd82142c50b08a934110dfe9.websockets
#   Type: CNAME
#   Priority: -
#   TTL: 30 mins
#   Data: _00d704c3c15d028c20a6d241e544cac4.xlfgrmvvlj.acm-validations.aws
resource "aws_cloudfront_distribution" "this" {
  enabled             = true
  default_root_object = "index.html"
  price_class         = "PriceClass_100" # Use only North America and Europe edge locations (cheapest option)
  aliases             = ["reviz.zmunk.dev"]
  depends_on          = [aws_acm_certificate_validation.this]

  origin {
    domain_name              = aws_s3_bucket.this.bucket_regional_domain_name
    origin_id                = "s3-reviz.zmunk.dev"
    origin_access_control_id = aws_cloudfront_origin_access_control.this.id
  }

  # Add API Gateway as a second origin
  origin {
    domain_name = "${aws_apigatewayv2_api.this.id}.execute-api.us-east-1.amazonaws.com"
    origin_id   = "api-gateway-origin"

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "https-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  # Route /api/* to API Gateway
  ordered_cache_behavior {
    path_pattern           = "/api/*"
    target_origin_id       = "api-gateway-origin"
    allowed_methods        = ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"]
    cached_methods         = ["GET", "HEAD"]
    viewer_protocol_policy = "redirect-to-https"
    cache_policy_id        = "4135ea2d-6df8-44a3-9df3-4b5a84be39ad" # CachingDisabled
    origin_request_policy_id = "b689b0a8-53d0-40ab-baf2-68738e2966ac" # AllViewerExceptHostHeader
  }

  custom_error_response {
    error_code         = 403
    response_code      = 200
    response_page_path = "/index.html"
  }

  custom_error_response {
    error_code         = 404
    response_code      = 200
    response_page_path = "/index.html"
  }

  default_cache_behavior {
    target_origin_id       = "s3-reviz.zmunk.dev"
    allowed_methods        = ["GET", "HEAD", "OPTIONS"]
    cached_methods         = ["GET", "HEAD"]
    viewer_protocol_policy = "redirect-to-https"
    min_ttl                = 0
    default_ttl            = 300
    max_ttl                = 300

    forwarded_values {
      query_string = false
      cookies {
        forward = "none"
      }
    }
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    acm_certificate_arn      = aws_acm_certificate.this.arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }
}

output "acm_validation_cname_record" {
  description = "DNS records that need to be created in Squarespace to validate the SSL certificate."
  value       = tolist(aws_acm_certificate.this.domain_validation_options)[0]
}

output "s3_bucket" {
  description = "Bucket name"
  value       = aws_s3_bucket.this.id
}

output "cloudfront_distribution_id" {
  value = aws_cloudfront_distribution.this.id
}

output "cloudfront_domain_name" {
  description = "Output the CloudFront distribution domain name and status"
  value       = aws_cloudfront_distribution.this.domain_name
}
