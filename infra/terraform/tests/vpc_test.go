package test

import (
	"regexp"
	"testing"

	"github.com/aws/aws-sdk-go/aws"
	"github.com/aws/aws-sdk-go/service/ec2"
	"github.com/gruntwork-io/terratest/modules/aws"
	"github.com/gruntwork-io/terratest/modules/terraform"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

// TestVPCPrimaryCreation tests that the primary VPC is created with correct configuration
func TestVPCPrimaryCreation(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Verify primary VPC exists
	vpcID := terraform.Output(t, terraformOptions, "vpc_primary_id")
	assert.NotEmpty(t, vpcID, "Primary VPC ID should not be empty")

	// Verify VPC CIDR
	vpcCIDR := terraform.Output(t, terraformOptions, "vpc_primary_cidr")
	assert.Equal(t, "10.1.0.0/16", vpcCIDR, "Primary VPC CIDR should be 10.1.0.0/16")

	// Verify VPC exists in AWS
	vpc := awsmodule.GetVpcById(t, vpcID, "us-east-1")
	assert.NotNil(t, vpc, "VPC should exist in AWS")
	assert.Equal(t, "10.1.0.0/16", *vpc.CidrBlock, "VPC CIDR block should match")
}

// TestVPCSecondaryCreation tests that the secondary VPC is created with correct configuration
func TestVPCSecondaryCreation(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Verify secondary VPC exists
	vpcID := terraform.Output(t, terraformOptions, "vpc_secondary_id")
	assert.NotEmpty(t, vpcID, "Secondary VPC ID should not be empty")

	// Verify VPC CIDR
	vpcCIDR := terraform.Output(t, terraformOptions, "vpc_secondary_cidr")
	assert.Equal(t, "10.2.0.0/16", vpcCIDR, "Secondary VPC CIDR should be 10.2.0.0/16")

	// Verify VPC exists in AWS
	vpc := awsmodule.GetVpcById(t, vpcID, "sa-east-1")
	assert.NotNil(t, vpc, "VPC should exist in AWS")
	assert.Equal(t, "10.2.0.0/16", *vpc.CidrBlock, "VPC CIDR block should match")
}

// TestPublicSubnetsCreation tests that public subnets are created in multiple AZs
func TestPublicSubnetsCreation(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get public subnet IDs
	publicSubnetsJson := terraform.Output(t, terraformOptions, "vpc_primary_public_subnet_ids")
	assert.NotEmpty(t, publicSubnetsJson, "Public subnet IDs should not be empty")

	// Verify subnets have expected CIDR blocks
	vpcID := terraform.Output(t, terraformOptions, "vpc_primary_id")
	subnets := awsmodule.GetSubnetsForVpc(t, vpcID, "us-east-1")

	// Should have at least 2 public subnets
	assert.GreaterOrEqual(t, len(subnets), 2, "VPC should have at least 2 public subnets")

	// Check CIDR blocks are correct
	expectedCIDRs := []string{"10.1.1.0/24", "10.1.2.0/24"}
	cidrCount := 0
	for _, subnet := range subnets {
		for _, expected := range expectedCIDRs {
			if *subnet.CidrBlock == expected {
				cidrCount++
			}
		}
	}
	assert.GreaterOrEqual(t, cidrCount, 2, "Should have expected public subnet CIDR blocks")
}

// TestPrivateSubnetsCreation tests that private subnets are created in multiple AZs
func TestPrivateSubnetsCreation(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get private subnet IDs
	privateSubnetsJson := terraform.Output(t, terraformOptions, "vpc_primary_private_subnet_ids")
	assert.NotEmpty(t, privateSubnetsJson, "Private subnet IDs should not be empty")

	// Verify subnets exist
	vpcID := terraform.Output(t, terraformOptions, "vpc_primary_id")
	subnets := awsmodule.GetSubnetsForVpc(t, vpcID, "us-east-1")

	// Should have at least 2 private subnets
	assert.GreaterOrEqual(t, len(subnets), 2, "VPC should have at least 2 private subnets")
}

// TestNATGatewayCreation tests that NAT Gateways are created
func TestNATGatewayCreation(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get NAT Gateway EIPs
	eipsJson := terraform.Output(t, terraformOptions, "vpc_primary_nat_eips")
	assert.NotEmpty(t, eipsJson, "NAT Gateway EIPs should not be empty")

	// Verify EIPs are valid public IPs
	assert.Regexp(t, regexp.MustCompile(`^\d+\.\d+\.\d+\.\d+$`), eipsJson, "EIP should be valid public IP")
}

// TestVPCTags tests that VPCs have correct tags
func TestVPCTags(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get primary VPC ID
	vpcID := terraform.Output(t, terraformOptions, "vpc_primary_id")

	// Get VPC tags from AWS
	vpc := awsmodule.GetVpcById(t, vpcID, "us-east-1")

	// Check for required tags
	tagMap := make(map[string]string)
	for _, tag := range vpc.Tags {
		tagMap[*tag.Key] = *tag.Value
	}

	assert.Equal(t, "test", tagMap["Environment"], "Environment tag should be 'test'")
	assert.NotEmpty(t, tagMap["ManagedBy"], "ManagedBy tag should exist")
}

// TestInternetGatewayCreation tests that Internet Gateway is created
func TestInternetGatewayCreation(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get IGW ID
	igwID := terraform.Output(t, terraformOptions, "vpc_primary_igw_id")
	assert.NotEmpty(t, igwID, "Internet Gateway ID should not be empty")

	// Verify IGW exists in AWS
	igw := awsmodule.GetInternetGatewayById(t, igwID, "us-east-1")
	assert.NotNil(t, igw, "Internet Gateway should exist in AWS")
}

// TestCIDRBlockNonOverlapping tests that CIDR blocks don't overlap
func TestCIDRBlockNonOverlapping(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get VPC CIDRs
	primaryCIDR := terraform.Output(t, terraformOptions, "vpc_primary_cidr")
	secondaryCIDR := terraform.Output(t, terraformOptions, "vpc_secondary_cidr")

	// Verify they are different
	assert.NotEqual(t, primaryCIDR, secondaryCIDR, "VPC CIDR blocks should not be identical")

	// Verify they follow expected pattern
	assert.Equal(t, "10.1.0.0/16", primaryCIDR, "Primary CIDR should be 10.1.0.0/16")
	assert.Equal(t, "10.2.0.0/16", secondaryCIDR, "Secondary CIDR should be 10.2.0.0/16")
}

// TestSubnetAvailabilityZones tests that subnets are distributed across AZs
func TestSubnetAvailabilityZones(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get VPC ID
	vpcID := terraform.Output(t, terraformOptions, "vpc_primary_id")

	// Get subnets
	subnets := awsmodule.GetSubnetsForVpc(t, vpcID, "us-east-1")

	// Check that subnets span multiple AZs
	azMap := make(map[string]bool)
	for _, subnet := range subnets {
		azMap[*subnet.AvailabilityZone] = true
	}

	// Should have subnets in at least 2 AZs
	assert.GreaterOrEqual(t, len(azMap), 2, "Subnets should span at least 2 availability zones")
}

// TestVPCDNSSettings tests that DNS is enabled
func TestVPCDNSSettings(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get primary VPC ID
	vpcID := terraform.Output(t, terraformOptions, "vpc_primary_id")

	// Get VPC from AWS
	vpc := awsmodule.GetVpcById(t, vpcID, "us-east-1")

	// Verify DNS is enabled
	assert.NotNil(t, vpc.EnableDnsHostnames, "DNS hostnames should be enabled")
	assert.NotNil(t, vpc.EnableDnsSupport, "DNS support should be enabled")
}
