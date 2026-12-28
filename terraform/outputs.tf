output "db_host" {
  description = "Endereco usado pela API e pela Lambda."
  value       = aws_db_instance.oficina.address
}

output "security_group_id" {
  description = "Grupo em que a Lambda libera o proprio acesso."
  value       = aws_security_group.database.id
}
