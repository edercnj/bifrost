# Terraform Tests - Bifrost Infrastructure

This directory contains automated tests for Bifrost Terraform infrastructure using Terratest.

## Prerequisites

### Install Go

```bash
# macOS
brew install go

# Linux
wget https://go.dev/dl/go1.21.0.linux-amd64.tar.gz
tar -C /usr/local -xzf go1.21.0.linux-amd64.tar.gz

# Verify installation
go version
```

### Install Terraform

```bash
# macOS
brew install terraform

# Linux
wget https://releases.hashicorp.com/terraform/1.5.0/terraform_1.5.0_linux_amd64.zip
unzip terraform_1.5.0_linux_amd64.zip -d /usr/local/bin

# Verify installation
terraform version
```

### Configure AWS Credentials

```bash
export AWS_PROFILE=bifrost-dev
# or
export AWS_ACCESS_KEY_ID=your-key-id
export AWS_SECRET_ACCESS_KEY=your-secret-key
```

## Running Tests

### Install Go Dependencies

```bash
cd tests
go mod download
```

### Run All Tests

```bash
go test -v -timeout 30m -parallel 4
```

### Run Specific Test

```bash
go test -v -timeout 30m -run TestVPCModule
```

### Run with Cleanup

Tests automatically clean up resources via `defer terraform.Destroy()`. To disable cleanup:

```bash
go test -v -timeout 30m -run TestVPCModule -preserve-terraform=true
```

### Run in Parallel

```bash
go test -v -timeout 30m -parallel 8 ./...
```

## Test Files

### vpc_test.go
Tests for the VPC module:
- VPC creation with correct CIDR
- Public subnet creation and tagging
- Private subnet creation and tagging
- NAT Gateway creation and EIP assignment
- Route table configuration
- Internet Gateway creation

### security_group_test.go
Tests for the security group module:
- Default security group (Deny All)
- ALB security group (HTTP/HTTPS)
- K8s nodes security group (inter-node traffic)
- Database security group (port 5432)
- Cache security group (Redis)
- Ingress/egress rules validation

### transit_gateway_test.go
Tests for Transit Gateway module:
- Transit Gateway creation
- VPC attachments (primary and secondary)
- Route propagation
- Cross-region connectivity

### Makefile
Helper targets for running tests:
```bash
make test          # Run all tests
make test-vpc      # Run VPC tests
make test-sg       # Run security group tests
make test-tgw      # Run Transit Gateway tests
make test-clean    # Clean up test resources
```

## Test Strategy

### Unit Tests
- Validate Terraform module outputs
- Check resource attributes
- Verify tagging compliance

### Integration Tests
- Deploy actual AWS resources
- Verify inter-component communication
- Test cross-region connectivity

### Cleanup
- Automatic via `terraform.Destroy()`
- Manual cleanup: `terraform destroy` in test directories

## Cost Considerations

Running tests creates actual AWS resources, which incurs charges:
- VPC: ~$0 (VPC itself is free)
- NAT Gateway: ~$0.045/hour (estimated $1-2 per test run)
- Transit Gateway: ~$0.05/hour per attachment (estimated $0.20-0.50 per test)
- Data Transfer: Minimal in testing
- **Estimated cost per full test run**: $2-5

To reduce costs:
1. Run tests only when necessary
2. Use smallest possible resource sizes
3. Parallelize tests (less total time)
4. Run in non-prod environments (dev)

## CI/CD Integration

These tests are run automatically in GitHub Actions:

```yaml
- name: Run Terratest
  run: |
    cd infra/terraform/tests
    go mod download
    go test -v -timeout 30m -parallel 4
```

## Troubleshooting

### Test Hangs

If test hangs (common with Terraform):

```bash
# Kill stuck processes
pkill -f terraform
pkill -f aws

# Increase timeout
go test -v -timeout 60m
```

### AWS Credentials Error

```bash
# Check credentials
aws sts get-caller-identity

# Set AWS profile
export AWS_PROFILE=bifrost-dev
```

### Terraform Lock Error

```bash
# Force unlock
terraform force-unlock LOCK_ID

# Or remove lock file
rm .terraform.lock.hcl
```

### Module Not Found

```bash
# Re-download modules
go mod tidy
go mod download

# Reinitialize Terraform
terraform init
```

## Test Development

### Add New Test

1. Create `feature_test.go` in tests directory
2. Use same pattern as existing tests:

```go
package test

import (
    "testing"
    "github.com/gruntwork-io/terratest/modules/terraform"
)

func TestNewFeature(t *testing.T) {
    t.Parallel()

    terraformOptions := &terraform.Options{
        TerraformDir: "../environments/dev",
        Vars: map[string]interface{}{
            "environment": "test",
        },
    }

    defer terraform.Destroy(t, terraformOptions)

    terraform.InitAndApply(t, terraformOptions)

    // Add assertions here
    output := terraform.Output(t, terraformOptions, "output_name")
    assert.NotEmpty(t, output)
}
```

3. Run test:
```bash
go test -v -timeout 30m -run TestNewFeature
```

## Resources

- [Terratest Documentation](https://terratest.gruntwork.io/)
- [Terraform AWS Provider](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [Go Testing Documentation](https://golang.org/pkg/testing/)
- [AWS SDK for Go](https://aws.amazon.com/sdk-for-go/)

## Support

For issues or questions about tests:

1. Check test output carefully
2. Review Terratest documentation
3. Check AWS CloudFormation events (via AWS Console)
4. Open GitHub issue with test failure logs

---

**Last Updated**: 2025-11-29
**Maintained By**: Platform Team
