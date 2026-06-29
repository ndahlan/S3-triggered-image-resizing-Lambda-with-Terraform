provider "aws" {
  region = "us-east-1"
}

# 1. Create the Raw Images Input Bucket
resource "aws_s3_bucket" "raw_bucket" {
  bucket        = "my-raw-images-upload-bucket-2026-tf"
  force_destroy = true
}

# 2. Create the Processed Thumbnails Output Bucket
resource "aws_s3_bucket" "processed_bucket" {
  bucket        = "my-processed-thumbnails-bucket-2026-tf"
  force_destroy = true
}

# 3. Automatically package your python file into a zip archive
data "archive_file" "lambda_zip" {
  type        = "zip"
  source_file = "lambda_function.py"
  output_path = "function.zip"
}

# 4. Create the IAM Execution Role for Lambda
resource "aws_iam_role" "lambda_role" {
  name = "image-thumbnailer-role-tf"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

# 5. Attach S3 and CloudWatch permission policies to the Role
resource "aws_iam_role_policy_attachment" "s3_access" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3FullAccess"
}

resource "aws_iam_role_policy_attachment" "logs_access" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# 6. Create the Lambda Function Container
resource "aws_lambda_function" "thumbnailer" {
  filename         = data.archive_file.lambda_zip.output_path
  function_name    = "ImageThumbnailer"
  role             = aws_iam_role.lambda_role.arn
  handler          = "lambda_function.lambda_handler"
  runtime          = "python3.12"
  timeout          = 60
  source_code_hash = filebase64sha256("function.zip")
}

# 7. Grant S3 Explicit Permission to wake up Lambda
resource "aws_lambda_permission" "allow_s3" {
  statement_id  = "AllowS3Invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.thumbnailer.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = aws_s3_bucket.raw_bucket.arn
}

# 8. Link the S3 Bucket Event Trigger to the Lambda Function
resource "aws_s3_bucket_notification" "bucket_notification" {
  bucket = aws_s3_bucket.raw_bucket.id

  lambda_function {
    lambda_function_arn = aws_lambda_function.thumbnailer.arn
    events              = ["s3:ObjectCreated:*"]
  }

  depends_on = [aws_lambda_permission.allow_s3]
}
