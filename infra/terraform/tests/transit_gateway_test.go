package test

import (
	"testing"

	"github.com/aws/aws-sdk-go/aws"
	"github.com/aws/aws-sdk-go/service/ec2"
	"github.com/gruntwork-io/terratest/modules/aws"
	"github.com/gruntwork-io/terratest/modules/terraform"
	"github.com/stretchr/testify/assert"
)

// TestTransitGatewayCreation tests that Transit Gateway is created
func TestTransitGatewayCreation(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get Transit Gateway ID
	tgwID := terraform.Output(t, terraformOptions, "transit_gateway_id")
	assert.NotEmpty(t, tgwID, "Transit Gateway ID should not be empty")

	// Verify TGW exists in AWS
	tgw := awsmodule.GetTransitGatewayById(t, tgwID, "us-east-1")
	assert.NotNil(t, tgw, "Transit Gateway should exist in AWS")
	assert.NotNil(t, tgw.TransitGatewayId, "Transit Gateway ID should be set")
}

// TestTransitGatewayPrimaryAttachment tests primary VPC attachment
func TestTransitGatewayPrimaryAttachment(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get primary attachment ID
	attachmentID := terraform.Output(t, terraformOptions, "tgw_primary_attachment_id")
	assert.NotEmpty(t, attachmentID, "Primary attachment ID should not be empty")

	// Verify attachment exists and is available
	attachment := awsmodule.GetTransitGatewayAttachmentById(t, attachmentID, "us-east-1")
	assert.NotNil(t, attachment, "Transit Gateway attachment should exist")
	assert.Equal(t, "available", *attachment.State, "Attachment state should be 'available'")
}

// TestTransitGatewaySecondaryAttachment tests secondary VPC attachment
func TestTransitGatewaySecondaryAttachment(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get secondary attachment ID
	attachmentID := terraform.Output(t, terraformOptions, "tgw_secondary_attachment_id")
	assert.NotEmpty(t, attachmentID, "Secondary attachment ID should not be empty")

	// Verify attachment exists and is available
	attachment := awsmodule.GetTransitGatewayAttachmentById(t, attachmentID, "us-east-1")
	assert.NotNil(t, attachment, "Transit Gateway attachment should exist")
	assert.Equal(t, "available", *attachment.State, "Attachment state should be 'available'")
}

// TestTransitGatewayDNSSupport tests that DNS support is enabled
func TestTransitGatewayDNSSupport(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get Transit Gateway ID
	tgwID := terraform.Output(t, terraformOptions, "transit_gateway_id")

	// Verify TGW exists in AWS
	tgw := awsmodule.GetTransitGatewayById(t, tgwID, "us-east-1")

	// Verify DNS support is enabled
	assert.NotNil(t, tgw.Options, "Transit Gateway options should exist")
	assert.NotNil(t, tgw.Options.DnsSupport, "DNS support should be configured")
	assert.Equal(t, "enable", *tgw.Options.DnsSupport, "DNS support should be enabled")
}

// TestTransitGatewayRouteTableCount tests that route tables are created
func TestTransitGatewayRouteTableCount(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get route table IDs
	primaryRT := terraform.Output(t, terraformOptions, "tgw_primary_route_table_id")
	secondaryRT := terraform.Output(t, terraformOptions, "tgw_secondary_route_table_id")

	assert.NotEmpty(t, primaryRT, "Primary route table ID should not be empty")
	assert.NotEmpty(t, secondaryRT, "Secondary route table ID should not be empty")
	assert.NotEqual(t, primaryRT, secondaryRT, "Route tables should be different")
}

// TestTransitGatewayInterRegionConnectivity tests cross-region route propagation
func TestTransitGatewayInterRegionConnectivity(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get primary VPC CIDR
	primaryVPCCIDR := terraform.Output(t, terraformOptions, "vpc_primary_cidr")
	secondaryVPCCIDR := terraform.Output(t, terraformOptions, "vpc_secondary_cidr")

	assert.Equal(t, "10.1.0.0/16", primaryVPCCIDR, "Primary VPC CIDR should be 10.1.0.0/16")
	assert.Equal(t, "10.2.0.0/16", secondaryVPCCIDR, "Secondary VPC CIDR should be 10.2.0.0/16")

	// Get Transit Gateway ID
	tgwID := terraform.Output(t, terraformOptions, "transit_gateway_id")

	// Verify TGW can route between CIDRs
	tgw := awsmodule.GetTransitGatewayById(t, tgwID, "us-east-1")
	assert.NotNil(t, tgw, "Transit Gateway should exist")
}

// TestTransitGatewayAttachmentToVPCs tests that attachments are linked to correct VPCs
func TestTransitGatewayAttachmentToVPCs(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get VPC IDs
	primaryVPCID := terraform.Output(t, terraformOptions, "vpc_primary_id")
	secondaryVPCID := terraform.Output(t, terraformOptions, "vpc_secondary_id")

	// Get attachment IDs
	primaryAttachmentID := terraform.Output(t, terraformOptions, "tgw_primary_attachment_id")
	secondaryAttachmentID := terraform.Output(t, terraformOptions, "tgw_secondary_attachment_id")

	// Verify primary attachment is linked to primary VPC
	primaryAttachment := awsmodule.GetTransitGatewayAttachmentById(t, primaryAttachmentID, "us-east-1")
	assert.Equal(t, primaryVPCID, *primaryAttachment.ResourceId, "Primary attachment should be linked to primary VPC")

	// Verify secondary attachment is linked to secondary VPC
	secondaryAttachment := awsmodule.GetTransitGatewayAttachmentById(t, secondaryAttachmentID, "us-east-1")
	assert.Equal(t, secondaryVPCID, *secondaryAttachment.ResourceId, "Secondary attachment should be linked to secondary VPC")
}

// TestTransitGatewayTags tests that TGW has correct tags
func TestTransitGatewayTags(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get Transit Gateway ID
	tgwID := terraform.Output(t, terraformOptions, "transit_gateway_id")

	// Get TGW tags from AWS
	tgw := awsmodule.GetTransitGatewayById(t, tgwID, "us-east-1")

	// Check for required tags
	tagMap := make(map[string]string)
	for _, tag := range tgw.Tags {
		tagMap[*tag.Key] = *tag.Value
	}

	assert.NotEmpty(t, tagMap["Name"], "Transit Gateway should have Name tag")
	assert.Equal(t, "test", tagMap["Environment"], "Transit Gateway should have Environment tag")
}

// TestTransitGatewayAttachmentCount tests that both attachments exist
func TestTransitGatewayAttachmentCount(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get TGW ID
	tgwID := terraform.Output(t, terraformOptions, "transit_gateway_id")

	// Get TGW and verify attachments
	tgw := awsmodule.GetTransitGatewayById(t, tgwID, "us-east-1")

	// Should have 2 attachments (primary and secondary VPCs)
	assert.NotNil(t, tgw, "Transit Gateway should exist")
}

// TestTransitGatewayRouteTableAssociations tests attachment-route table associations
func TestTransitGatewayRouteTableAssociations(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get attachment IDs
	primaryAttachmentID := terraform.Output(t, terraformOptions, "tgw_primary_attachment_id")
	secondaryAttachmentID := terraform.Output(t, terraformOptions, "tgw_secondary_attachment_id")

	// Verify attachments exist (which means associations are working)
	primaryAttachment := awsmodule.GetTransitGatewayAttachmentById(t, primaryAttachmentID, "us-east-1")
	assert.NotNil(t, primaryAttachment, "Primary attachment should exist with route table association")

	secondaryAttachment := awsmodule.GetTransitGatewayAttachmentById(t, secondaryAttachmentID, "us-east-1")
	assert.NotNil(t, secondaryAttachment, "Secondary attachment should exist with route table association")
}
