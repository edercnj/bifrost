output "default_sg_id" {
  description = "ID of the default Deny All security group"
  value       = aws_security_group.default.id
}

output "alb_sg_id" {
  description = "ID of the ALB security group"
  value       = aws_security_group.alb.id
}

output "k8s_nodes_sg_id" {
  description = "ID of the Kubernetes nodes security group"
  value       = aws_security_group.k8s_nodes.id
}

output "database_sg_id" {
  description = "ID of the database security group"
  value       = aws_security_group.database.id
}

output "cache_sg_id" {
  description = "ID of the cache security group"
  value       = aws_security_group.cache.id
}
