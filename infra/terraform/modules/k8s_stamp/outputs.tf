output "cluster_name" {
  description = "Nome do cluster EKS provisionado"
  value       = aws_eks_cluster.this.name
}

output "cluster_endpoint" {
  description = "Endpoint HTTPS do control plane"
  value       = aws_eks_cluster.this.endpoint
}

output "cluster_ca_certificate" {
  description = "Certificado CA (base64) do cluster"
  value       = aws_eks_cluster.this.certificate_authority[0].data
}

output "node_group_names" {
  description = "Lista com os node groups criados"
  value = [
    aws_eks_node_group.stateless.node_group_name,
    aws_eks_node_group.stateful.node_group_name
  ]
}

output "security_group_ids" {
  description = "Security Groups associados ao Stamp"
  value = {
    control_plane = aws_security_group.cluster.id
    nodes         = aws_security_group.nodes.id
  }
}

output "ebs_csi_role_arn" {
  description = "IAM Role usada pelo addon EBS CSI"
  value       = aws_iam_role.ebs_csi.arn
}
