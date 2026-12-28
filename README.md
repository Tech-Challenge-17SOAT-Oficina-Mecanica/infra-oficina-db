# infra-oficina-db

Infraestrutura do banco de dados da oficina mecânica na AWS, com Terraform: **PostgreSQL 16 no Amazon RDS**
([ADR-001](https://github.com/Tech-Challenge-17SOAT-Oficina-Mecanica/pos-fiap-oficina-mecanica/blob/main/docs/adrs/ADR-001-aws-como-provedora-de-nuvem.md)).

## O que é criado

| Recurso | Configuração |
| --- | --- |
| Instância RDS | `db.t3.micro`, 20 GB, uma zona, criptografada e sem acesso público |
| Security group | Aceita a porta 5432 somente a partir do cluster EKS |
| Parameter group | Exige conexão com TLS |

```mermaid
flowchart LR
    subgraph AWS["AWS · us-east-1"]
        EKS[API no EKS] -->|5432 com TLS| RDS
        subgraph RDS["Amazon RDS · PostgreSQL 16"]
            H[(oficina_homologacao)]
            P[(oficina_producao)]
        end
    end
```

Os dois ambientes usam a mesma instância, com um banco para cada um. Os bancos, as **migrations** e os dados iniciais
ficam em [`pos-fiap-oficina-mecanica`](https://github.com/Tech-Challenge-17SOAT-Oficina-Mecanica/pos-fiap-oficina-mecanica)
e são aplicados no deploy da API, porque o RDS só é acessível de dentro da rede.

## Ordem de execução entre os repositórios

1. `infra-oficina-k8s`: cluster, bucket de estados e rede de origem.
2. **`infra-oficina-db`**: este repositório. Sem o cluster, a pipeline para com uma mensagem.
3. `pos-fiap-oficina-mecanica`: migrations e API.
4. `app-lambda-oficina-auth`: autenticação por CPF.

## CI/CD

| Evento | O que acontece |
| --- | --- |
| Pull request | Valida workflows, scripts e Terraform, sem acessar a AWS |
| Merge na `homolog` | Mostra o plano do Terraform, sem alterar recursos |
| Merge na `main` | Aplica o Terraform |

A pipeline bloqueia planos que removem ou substituem recursos ou que trocam a senha do banco.

## Configuração

Em **Settings → Secrets and variables → Actions**, de preferência na organização:

| Tipo | Nome | Valor |
| --- | --- | --- |
| Variable | `AWS_ACCOUNT_ID` | ID de 12 dígitos da conta |
| Variable | `DEPLOY_ENABLED` | `true` para permitir o acesso à AWS. Sem ela, só as validações rodam |
| Secret | `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` | Sessão do AWS Academy, renovada a cada uso |
| Secret | `AWS_DB_PASSWORD` | Senha do banco: 16 ou mais letras, números, `_` ou `-`. O deploy da API usa a mesma |

## Remoção

A instância tem proteção contra exclusão. Para removê-la, desative `db_deletion_protection`, aplique e só então
execute o `destroy`. Um snapshot final é criado; se já existir outro com o mesmo nome, troque
`final_snapshot_suffix`.

## Testes locais

```bash
bash scripts/test-provision.sh
```

Usam AWS e Terraform simulados. O `apply` real só é verificado com as credenciais do Academy.
