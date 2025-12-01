terraform {
  backend "s3" {
    bucket                      = "bifrost-terraform-state"
    key                         = "envs/dev/terraform.tfstate"
    region                      = "us-east-1"
    dynamodb_table              = "bifrost-terraform-locks"
    encrypt                     = true
    endpoint                    = "http://localhost:4566"
    dynamodb_endpoint           = "http://localhost:4566"
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    force_path_style            = true
  }
}