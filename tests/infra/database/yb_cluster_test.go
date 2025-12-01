package database

import (
	"path/filepath"
	"testing"

	"github.com/gruntwork-io/terratest/modules/helm"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func TestYugabyteDBHelmChart(t *testing.T) {
	t.Parallel()

	// Path to the helm chart we want to test
	helmChartPath, err := filepath.Abs("../../../infra/helm/yb-bifrost")
	require.NoError(t, err)

	// Options to use when rendering the chart
	options := &helm.Options{
		ValuesFiles: []string{filepath.Join(helmChartPath, "values.yaml")},
	}

	// Test 1: Render the chart and verify the YBCluster resource
	output := helm.RenderTemplate(t, options, helmChartPath, "yb-bifrost", []string{"templates/yb-cluster.yaml"})

	// Unmarshal the YAML
	var resource map[string]interface{}
	helm.UnmarshalK8SYaml(t, output, &resource)

	// Verify Kind and Name
	assert.Equal(t, "YBCluster", resource["kind"])
	assert.Equal(t, "yb-bifrost", resource["metadata"].(map[string]interface{})["name"])

	// Verify Spec
	spec := resource["spec"].(map[string]interface{})
	assert.Equal(t, float64(3), spec["replicationFactor"])

	// Verify Master Configuration
	master := spec["master"].(map[string]interface{})
	assert.Equal(t, float64(3), master["replicas"])
	
	masterStorage := master["storage"].(map[string]interface{})
	assert.Equal(t, "yb-gp3", masterStorage["storageClassName"])

	// Verify TServer Configuration
	tserver := spec["tserver"].(map[string]interface{})
	assert.Equal(t, float64(3), tserver["replicas"])
	
	tserverStorage := tserver["storage"].(map[string]interface{})
	assert.Equal(t, "yb-gp3", tserverStorage["storageClassName"])

	// Verify GFlags
	tserverGFlags := spec["tserverGFlags"].(map[string]interface{})
	assert.Equal(t, "INFO", tserverGFlags["ysql_log_min_messages"])
}
