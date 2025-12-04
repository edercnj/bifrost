terraform {
  required_version = ">= 1.6.0"
}

module "network" {
  source = "../../modules/network"
}

module "k8s_stamp" {
  source     = "../../modules/k8s_stamp"
  depends_on = [module.network]
}
