# Seção 1: Configuração do Terraform e do Provedor AWS
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

# Seção 2: O Banco de Dados - Tabela no DynamoDB para guardar o contador
resource "aws_dynamodb_table" "visit_counter_table" {
  name         = "PortfolioVisitCounter"
  billing_mode = "PAY_PER_REQUEST" # Perfeito para o Free Tier!
  hash_key     = "ID"

  attribute {
    name = "ID"
    type = "S" # S = String
  }
}

# Seção 3: As Permissões - O "crachá" que nossa função Lambda usará
resource "aws_iam_role" "lambda_exec_role" {
  name = "lambda_visit_counter_role"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17",
    Statement = [
      {
        Action    = "sts:AssumeRole",
        Effect    = "Allow",
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })
}

# Anexa as permissões ao "crachá"
resource "aws_iam_role_policy" "lambda_policy" {
  name = "lambda_visit_counter_policy"
  role = aws_iam_role.lambda_exec_role.id
  policy = jsonencode({
    Version   = "2012-10-17",
    Statement = [
      # Permissão para escrever logs (para debugging)
      {
        Action   = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"],
        Effect   = "Allow",
        Resource = "arn:aws:logs:*:*:*"
      },
      # Permissão para atualizar a tabela do DynamoDB
      {
        Action   = ["dynamodb:UpdateItem"],
        Effect   = "Allow",
        Resource = aws_dynamodb_table.visit_counter_table.arn
      }
    ]
  })
}

# Seção 4: Empacotando o código Python em um arquivo .zip
data "archive_file" "lambda_zip" {
  type        = "zip"
  source_file = "lambda_function.py"
  output_path = "lambda_function.zip"
}

# Seção 5: A Função Lambda - O "cérebro" que roda nosso código
resource "aws_lambda_function" "visit_counter_lambda" {
  function_name    = "PortfolioVisitCounterFunction"
  handler          = "lambda_function.lambda_handler"
  runtime          = "python3.9"
  role             = aws_iam_role.lambda_exec_role.arn
  filename         = data.archive_file.lambda_zip.output_path
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256

  environment {
    variables = {
      TABLE_NAME = aws_dynamodb_table.visit_counter_table.name
    }
  }
}

# Seção 6: A Porta de Entrada - O API Gateway que cria a URL pública
resource "aws_apigatewayv2_api" "lambda_api" {
  name          = "visit-counter-api"
  protocol_type = "HTTP"
}

resource "aws_apigatewayv2_integration" "api_integration" {
  api_id           = aws_apigatewayv2_api.lambda_api.id
  integration_type = "AWS_PROXY"
  integration_uri  = aws_lambda_function.visit_counter_lambda.invoke_arn
}

resource "aws_apigatewayv2_route" "api_route" {
  api_id    = aws_apigatewayv2_api.lambda_api.id
  route_key = "GET /"
  target    = "integrations/${aws_apigatewayv2_integration.api_integration.id}"
}

resource "aws_apigatewayv2_stage" "api_stage" {
  api_id      = aws_apigatewayv2_api.lambda_api.id
  name        = "$default"
  auto_deploy = true
}

resource "aws_lambda_permission" "api_lambda_permission" {
  statement_id  = "AllowAPIGatewayToInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.visit_counter_lambda.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.lambda_api.execution_arn}/*/*"
}

# Seção 7: A Saída - Mostra a URL final para nós no terminal
output "api_endpoint_url" {
  description = "A URL pública do nosso contador de visitas."
  value       = aws_apigatewayv2_stage.api_stage.invoke_url
}
