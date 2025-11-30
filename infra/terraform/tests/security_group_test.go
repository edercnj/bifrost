package test

import (
	"testing"

	"github.com/aws/aws-sdk-go/aws"
	"github.com/aws/aws-sdk-go/service/ec2"
	"github.com/gruntwork-io/terratest/modules/aws"
	"github.com/gruntwork-io/terratest/modules/terraform"
	"github.com/stretchr/testify/assert"
)

// TestDefaultSecurityGroupDenyAll tests that default SG blocks all ingress
func TestDefaultSecurityGroupDenyAll(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get default security group ID
	sgID := terraform.Output(t, terraformOptions, "sg_primary_default_id")
	assert.NotEmpty(t, sgID, "Default security group ID should not be empty")

	// Get security group from AWS
	sg := awsmodule.GetSecurityGroupById(t, sgID, "us-east-1")

	// Verify no ingress rules (Deny All)
	assert.Empty(t, sg.IpPermissions, "Default security group should have no ingress rules (Deny All)")

	// Verify egress rules allow all
	assert.NotEmpty(t, sg.IpPermissionsEgress, "Default security group should have egress rules")
}

// TestALBSecurityGroupHTTP tests that ALB SG allows HTTP
func TestALBSecurityGroupHTTP(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get ALB security group ID
	sgID := terraform.Output(t, terraformOptions, "sg_primary_alb_id")
	assert.NotEmpty(t, sgID, "ALB security group ID should not be empty")

	// Get security group from AWS
	sg := awsmodule.GetSecurityGroupById(t, sgID, "us-east-1")

	// Verify HTTP rule exists
	httpRuleFound := false
	for _, rule := range sg.IpPermissions {
		if *rule.FromPort == 80 && *rule.ToPort == 80 && *rule.IpProtocol == "tcp" {
			httpRuleFound = true
			// Check CIDR is 0.0.0.0/0
			if len(rule.IpRanges) > 0 {
				assert.Equal(t, "0.0.0.0/0", *rule.IpRanges[0].CidrIp, "HTTP should be open to 0.0.0.0/0")
			}
		}
	}
	assert.True(t, httpRuleFound, "ALB security group should allow HTTP (port 80)")
}

// TestALBSecurityGroupHTTPS tests that ALB SG allows HTTPS
func TestALBSecurityGroupHTTPS(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get ALB security group ID
	sgID := terraform.Output(t, terraformOptions, "sg_primary_alb_id")

	// Get security group from AWS
	sg := awsmodule.GetSecurityGroupById(t, sgID, "us-east-1")

	// Verify HTTPS rule exists
	httpsRuleFound := false
	for _, rule := range sg.IpPermissions {
		if *rule.FromPort == 443 && *rule.ToPort == 443 && *rule.IpProtocol == "tcp" {
			httpsRuleFound = true
			if len(rule.IpRanges) > 0 {
				assert.Equal(t, "0.0.0.0/0", *rule.IpRanges[0].CidrIp, "HTTPS should be open to 0.0.0.0/0")
			}
		}
	}
	assert.True(t, httpsRuleFound, "ALB security group should allow HTTPS (port 443)")
}

// TestK8sNodesSecurityGroupInterNodeTraffic tests inter-node communication
func TestK8sNodesSecurityGroupInterNodeTraffic(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get K8s nodes security group ID
	sgID := terraform.Output(t, terraformOptions, "sg_primary_k8s_nodes_id")
	assert.NotEmpty(t, sgID, "K8s nodes security group ID should not be empty")

	// Get security group from AWS
	sg := awsmodule.GetSecurityGroupById(t, sgID, "us-east-1")

	// Verify inter-node TCP traffic is allowed
	interNodeTCPFound := false
	for _, rule := range sg.IpPermissions {
		if *rule.FromPort == 0 && *rule.ToPort == 65535 && *rule.IpProtocol == "tcp" {
			interNodeTCPFound = true
			// Should allow from VPC CIDR
			if len(rule.IpRanges) > 0 {
				assert.Contains(t, *rule.IpRanges[0].CidrIp, "10.1", "Inter-node traffic should be from VPC CIDR")
			}
		}
	}
	assert.True(t, interNodeTCPFound, "K8s nodes SG should allow inter-node TCP traffic")
}

// TestK8sNodesSecurityGroupNodePort tests NodePort range
func TestK8sNodesSecurityGroupNodePort(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get K8s nodes security group ID
	sgID := terraform.Output(t, terraformOptions, "sg_primary_k8s_nodes_id")

	// Get security group from AWS
	sg := awsmodule.GetSecurityGroupById(t, sgID, "us-east-1")

	// Verify NodePort range (30000-32767) is allowed
	nodePortFound := false
	for _, rule := range sg.IpPermissions {
		if *rule.FromPort == 30000 && *rule.ToPort == 32767 {
			nodePortFound = true
		}
	}
	assert.True(t, nodePortFound, "K8s nodes SG should allow NodePort range (30000-32767)")
}

// TestDatabaseSecurityGroupPostgreSQL tests that PostgreSQL port is allowed
func TestDatabaseSecurityGroupPostgreSQL(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get database security group ID
	sgID := terraform.Output(t, terraformOptions, "sg_primary_database_id")
	assert.NotEmpty(t, sgID, "Database security group ID should not be empty")

	// Get security group from AWS
	sg := awsmodule.GetSecurityGroupById(t, sgID, "us-east-1")

	// Verify PostgreSQL port (5432) is allowed
	postgresFound := false
	for _, rule := range sg.IpPermissions {
		if *rule.FromPort == 5432 && *rule.ToPort == 5432 && *rule.IpProtocol == "tcp" {
			postgresFound = true
		}
	}
	assert.True(t, postgresFound, "Database SG should allow PostgreSQL (port 5432)")
}

// TestDatabaseSecurityGroupYugabytereplication tests YugabyteDB replication port
func TestDatabaseSecurityGroupYugabytereplication(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get database security group ID
	sgID := terraform.Output(t, terraformOptions, "sg_primary_database_id")

	// Get security group from AWS
	sg := awsmodule.GetSecurityGroupById(t, sgID, "us-east-1")

	// Verify YugabyteDB replication port (5433) is allowed
	yugabyteReplFound := false
	for _, rule := range sg.IpPermissions {
		if *rule.FromPort == 5433 && *rule.ToPort == 5433 && *rule.IpProtocol == "tcp" {
			yugabyteReplFound = true
		}
	}
	assert.True(t, yugabyteReplFound, "Database SG should allow YugabyteDB replication (port 5433)")
}

// TestCacheSecurityGroupRedis tests that Redis port is allowed
func TestCacheSecurityGroupRedis(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get cache security group ID
	sgID := terraform.Output(t, terraformOptions, "sg_primary_cache_id")
	assert.NotEmpty(t, sgID, "Cache security group ID should not be empty")

	// Get security group from AWS
	sg := awsmodule.GetSecurityGroupById(t, sgID, "us-east-1")

	// Verify Redis port (6379) is allowed
	redisFound := false
	for _, rule := range sg.IpPermissions {
		if *rule.FromPort == 6379 && *rule.ToPort == 6379 && *rule.IpProtocol == "tcp" {
			redisFound = true
		}
	}
	assert.True(t, redisFound, "Cache SG should allow Redis (port 6379)")
}

// TestSecurityGroupTags tests that security groups have correct tags
func TestSecurityGroupTags(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Get ALB security group ID
	sgID := terraform.Output(t, terraformOptions, "sg_primary_alb_id")

	// Get security group from AWS
	sg := awsmodule.GetSecurityGroupById(t, sgID, "us-east-1")

	// Check for Name tag
	tagMap := make(map[string]string)
	for _, tag := range sg.Tags {
		tagMap[*tag.Key] = *tag.Value
	}

	assert.NotEmpty(t, tagMap["Name"], "Security group should have Name tag")
}

// TestSecurityGroupCount tests that all expected security groups are created
func TestSecurityGroupCount(t *testing.T) {
	t.Parallel()

	terraformOptions := &terraform.Options{
		TerraformDir: "../environments/dev",
		Vars: map[string]interface{}{
			"environment": "test",
		},
	}

	defer terraform.Destroy(t, terraformOptions)

	terraform.InitAndApply(t, terraformOptions)

	// Verify all security group IDs are present
	defaultSG := terraform.Output(t, terraformOptions, "sg_primary_default_id")
	albSG := terraform.Output(t, terraformOptions, "sg_primary_alb_id")
	k8sSG := terraform.Output(t, terraformOptions, "sg_primary_k8s_nodes_id")
	dbSG := terraform.Output(t, terraformOptions, "sg_primary_database_id")
	cacheSG := terraform.Output(t, terraformOptions, "sg_primary_cache_id")

	assert.NotEmpty(t, defaultSG, "Default security group should be created")
	assert.NotEmpty(t, albSG, "ALB security group should be created")
	assert.NotEmpty(t, k8sSG, "K8s nodes security group should be created")
	assert.NotEmpty(t, dbSG, "Database security group should be created")
	assert.NotEmpty(t, cacheSG, "Cache security group should be created")
}
