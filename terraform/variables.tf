variable "cluster_name" {
  description = "Cluster criado por infra-oficina-k8s."
  type        = string
  default     = "oficina-academy"
}

variable "db_password" {
  description = "Senha do PostgreSQL. O deploy da API usa o mesmo Secret. Nunca versionar."
  type        = string
  sensitive   = true
  validation {
    condition     = can(regex("^[A-Za-z0-9_-]{16,}$", var.db_password))
    error_message = "Use pelo menos 16 caracteres alfanumericos, _ ou -."
  }
}

variable "db_deletion_protection" {
  description = "Desativar explicitamente antes da remocao definitiva do laboratorio."
  type        = bool
  default     = true
}

variable "final_snapshot_suffix" {
  description = "Final do nome do snapshot criado na remocao. Trocar se ja existir um snapshot com o mesmo nome."
  type        = string
  default     = "final-1"
}
