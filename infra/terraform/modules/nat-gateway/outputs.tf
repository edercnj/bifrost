output "nat_gateway_ids" {
  description = "IDs of NAT Gateways in the VPC"
  value       = data.aws_nat_gateways.vpc.ids
}

output "nat_gateway_details" {
  description = "Details of NAT Gateways"
  value = [
    for ng in data.aws_nat_gateways.vpc.nat_gateways : {
      id                = ng.id
      subnet_id         = ng.subnet_id
      allocation_id     = ng.allocation_id
      public_ip         = ng.public_ip
      network_interface = ng.network_interface_id
    }
  ]
}
