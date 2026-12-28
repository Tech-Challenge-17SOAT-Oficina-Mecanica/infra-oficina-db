mock_provider "aws" {}

override_data {
  target = data.aws_eks_cluster.oficina
  values = {
    vpc_config = [{
      vpc_id                    = "vpc-test"
      subnet_ids                = ["subnet-a", "subnet-b"]
      cluster_security_group_id = "sg-cluster"
      security_group_ids        = []
      endpoint_private_access   = true
      endpoint_public_access    = false
      public_access_cidrs       = []
    }]
  }
}

variables {
  db_password = "fake-test-only-password-123456"
}

run "banco_privado_e_protegido" {
  command = plan
  assert {
    condition     = aws_db_instance.oficina.engine == "postgres" && aws_db_instance.oficina.engine_version == "16"
    error_message = "O banco deve ser PostgreSQL 16, como na ADR-001."
  }
  assert {
    condition     = !aws_db_instance.oficina.publicly_accessible && aws_db_instance.oficina.storage_encrypted
    error_message = "O banco deve ser privado e ter armazenamento criptografado."
  }
  assert {
    condition = (
      aws_vpc_security_group_ingress_rule.database_from_eks.referenced_security_group_id == "sg-cluster" &&
      aws_vpc_security_group_ingress_rule.database_from_eks.from_port == 5432 &&
      aws_vpc_security_group_ingress_rule.database_from_eks.cidr_ipv4 == null &&
      aws_vpc_security_group_ingress_rule.database_from_eks.cidr_ipv6 == null
    )
    error_message = "O banco so deve aceitar PostgreSQL do security group do EKS, sem CIDR aberto."
  }
  assert {
    condition     = aws_db_instance.oficina.deletion_protection && !aws_db_instance.oficina.skip_final_snapshot && aws_db_instance.oficina.storage_type == "gp2"
    error_message = "Preservar protecao contra exclusao, snapshot final e armazenamento permitido pelo Academy."
  }
}

run "rejeita_senha_fraca" {
  command = plan
  variables { db_password = "curta" }
  expect_failures = [var.db_password]
}
