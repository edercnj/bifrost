output "transit_gateway_id" {
  description = "ID of the Transit Gateway"
  value       = aws_ec2_transit_gateway.main.id
}

output "tgw_primary_attachment_id" {
  description = "ID of the Transit Gateway attachment in primary region"
  value       = aws_ec2_transit_gateway_vpc_attachment.primary.id
}

output "tgw_secondary_attachment_id" {
  description = "ID of the Transit Gateway attachment in secondary region"
  value       = aws_ec2_transit_gateway_vpc_attachment.secondary.id
}

output "tgw_primary_route_table_id" {
  description = "ID of the Transit Gateway route table for primary region"
  value       = aws_ec2_transit_gateway_route_table.primary.id
}

output "tgw_secondary_route_table_id" {
  description = "ID of the Transit Gateway route table for secondary region"
  value       = aws_ec2_transit_gateway_route_table.secondary.id
}

output "tgw_arn" {
  description = "ARN of the Transit Gateway"
  value       = aws_ec2_transit_gateway.main.arn
}
