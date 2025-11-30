.PHONY: test test-vpc test-sg test-tgw test-clean help fmt validate

# Variables
TIMEOUT ?= 30m
PARALLEL ?= 4
TEST_ENV ?= dev

help:
	@echo "Terraform Test Targets"
	@echo "======================="
	@echo ""
	@echo "test              - Run all tests"
	@echo "test-vpc          - Run VPC module tests"
	@echo "test-sg           - Run security group tests"
	@echo "test-tgw          - Run transit gateway tests"
	@echo "test-clean        - Clean up test resources"
	@echo "fmt               - Format Go code"
	@echo "validate          - Validate Terraform syntax"
	@echo ""
	@echo "Variables:"
	@echo "  TIMEOUT=30m       - Test timeout (default: 30m)"
	@echo "  PARALLEL=4        - Number of parallel tests (default: 4)"
	@echo "  TEST_ENV=dev      - Environment to test (default: dev)"
	@echo ""
	@echo "Examples:"
	@echo "  make test"
	@echo "  make test-vpc TIMEOUT=60m"
	@echo "  make test-sg PARALLEL=2"

## Run all tests
test:
	@echo "Running all Terratest tests..."
	@go mod download
	@go test -v -timeout $(TIMEOUT) -parallel $(PARALLEL) -run . ./...

## Run VPC tests only
test-vpc:
	@echo "Running VPC module tests..."
	@go mod download
	@go test -v -timeout $(TIMEOUT) -parallel $(PARALLEL) -run TestVPC ./...

## Run security group tests only
test-sg:
	@echo "Running security group tests..."
	@go mod download
	@go test -v -timeout $(TIMEOUT) -parallel $(PARALLEL) -run TestSecurityGroup ./...

## Run transit gateway tests only
test-tgw:
	@echo "Running transit gateway tests..."
	@go mod download
	@go test -v -timeout $(TIMEOUT) -parallel $(PARALLEL) -run TestTransitGateway ./...

## Clean up test resources (terraform destroy)
test-clean:
	@echo "Cleaning up test resources in $(TEST_ENV)..."
	@cd ../environments/$(TEST_ENV) && terraform destroy -auto-approve
	@echo "Cleanup complete"

## Format Go code
fmt:
	@echo "Formatting Go code..."
	@go fmt ./...
	@echo "Done"

## Validate Terraform modules
validate:
	@echo "Validating Terraform modules..."
	@cd ../modules/vpc && terraform validate
	@cd ../modules/security-group && terraform validate
	@cd ../modules/transit-gateway && terraform validate
	@echo "All modules valid"

## Run tests with coverage
coverage:
	@echo "Running tests with coverage..."
	@go mod download
	@go test -v -timeout $(TIMEOUT) -cover ./...

## List available test targets
list:
	@grep "^## " Makefile | sed 's/^## //'
