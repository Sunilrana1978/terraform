# Module: networking

Creates a production-ready VPC with public/private subnets across multiple Availability Zones.

## What It Creates

- VPC with DNS hostnames and support enabled
- Public subnets (one per AZ) with Internet Gateway route
- Private subnets (one per AZ) with NAT Gateway route
- Elastic IPs for NAT Gateways
- NAT Gateways (one per AZ for high availability)
- Route tables with correct associations

## Usage

```hcl
module "networking" {
  source = "../../modules/networking"

  project     = "myapp"
  environment = "prod"
  vpc_cidr    = "10.0.0.0/16"

  availability_zones   = ["us-west-2a", "us-west-2b", "us-west-2c"]
  public_subnet_cidrs  = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
  private_subnet_cidrs = ["10.0.10.0/24", "10.0.11.0/24", "10.0.12.0/24"]
  enable_nat_gateway   = true

  common_tags = {
    Project     = "myapp"
    Environment = "prod"
    ManagedBy   = "terraform"
  }
}
```

## Inputs

| Name                 | Description                     | Type         | Required |
|----------------------|---------------------------------|--------------|----------|
| project              | Project name                    | string       | yes      |
| environment          | dev / staging / prod            | string       | yes      |
| vpc_cidr             | CIDR for VPC                    | string       | yes      |
| public_subnet_cidrs  | List of public subnet CIDRs     | list(string) | yes      |
| private_subnet_cidrs | List of private subnet CIDRs    | list(string) | yes      |
| availability_zones   | List of AZs                     | list(string) | yes      |
| enable_nat_gateway   | Create NAT Gateways             | bool         | no       |
| common_tags          | Tags applied to all resources   | map(string)  | no       |

## Outputs

| Name                | Description                |
|---------------------|----------------------------|
| vpc_id              | VPC ID                     |
| vpc_cidr            | VPC CIDR block             |
| public_subnet_ids   | List of public subnet IDs  |
| private_subnet_ids  | List of private subnet IDs |
| nat_gateway_ids     | List of NAT Gateway IDs    |
