# A change that should never ship. demo.sh plans it for real and the policies stop it.
terraform {
  required_version = ">= 1.11"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "us-west-2"
}

resource "aws_security_group" "ssh" {
  name        = "debug-ssh"
  description = "open for a minute"
  vpc_id      = "vpc-0123456789abcdef0"

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_instance" "big" {
  ami           = "ami-0123456789abcdef0"
  instance_type = "m7i.8xlarge"
}

resource "aws_nat_gateway" "extra" {
  allocation_id = "eipalloc-0123456789abcdef0"
  subnet_id     = "subnet-0123456789abcdef0"
}
