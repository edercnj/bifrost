package test

import (
	"testing"

	"github.com/gruntwork-io/terratest/modules/terraform"
	"github.com/stretchr/testify/assert"
)

func TestNetworkModule(t *testing.T) {
	t.Parallel()

	// Retryable errors are common with infrastructure creation
	terraformOptions := terraform.WithDefaultRetryableErrors(t, &terraform.Options{
		TerraformDir: "../../../infra/terraform/modules/network",

		// Variables to pass to our Terraform module using -var options
		Vars: map[string]interface{}{
			"cidr_block":      "10.0.0.0/16",
			"environment":     "test",
			"bounded_context": "InfraTest",
			"service_name":    "NetworkModuleTest",
			"public_subnets": []map[string]string{
				{"az": "us-east-1a", "cidr": "10.0.1.0/24"},
				{"az": "us-east-1b", "cidr": "10.0.2.0/24"},
			},
			"private_subnets": []map[string]string{
				{"az": "us-east-1a", "cidr": "10.0.10.0/24"},
				{"az": "us-east-1b", "cidr": "10.0.11.0/24"},
			},
		},

		// Disable colors in Terraform commands so its easier to parse stdout/stderr
		NoColor: true,
	})

	// At the end of the test, run `terraform destroy` to clean up any resources that were created
	defer terraform.Destroy(t, terraformOptions)

	// This will run `terraform init` and `terraform apply` and fail the test if there are any errors
	terraform.InitAndApply(t, terraformOptions)

	// Validate VPC ID Output
	vpcID := terraform.Output(t, terraformOptions, "vpc_id")
	assert.NotEmpty(t, vpcID, "VPC ID should not be empty")

	// Validate Subnet IDs Output
	publicSubnets := terraform.OutputList(t, terraformOptions, "public_subnet_ids")
	assert.Equal(t, 2, length(publicSubnets), "Should have created 2 public subnets")

	privateSubnets := terraform.OutputList(t, terraformOptions, "private_subnet_ids")
	assert.Equal(t, 2, length(privateSubnets), "Should have created 2 private subnets")
}

func length(list []string) int {
	return len(list)
}
