# terraform-modules

Shared Terraform modules that Murmur customers run in **their own cloud
accounts** to onboard onto Murmur. The modules set up federated access for
agent VM placement or for reading logs from selected cloud resources.

This repository is **private for now** and intended to become **public-readable**
soon, so everything here is written to be self-contained and safe to share —
just the resources you apply in your own account, with no secrets.

## Layout

Modules live under `modules/<name>`, one directory per module:

```
terraform-modules/
└── modules/
    ├── gcp-wif/              GCP VM placement
    ├── aws-wif/              AWS VM placement
    ├── gcp-log-source-wif/   One Cloud Logging view
    └── aws-log-source-wif/   One CloudWatch Logs group
```

## Consuming a module

Modules are consumed via a **git source**, pinned to a release tag or immutable commit with
`?ref=<tag>` — this repo is **not** published to the Terraform Registry.

```hcl
module "murmur_wif" {
  source = "git::https://github.com/prassoai/terraform-modules.git//modules/gcp-wif?ref=f1825c3352f1955715344becbc2aafcda0728738"

  project_id = "acme-murmur-vms"
  tenant_id  = "github_app/12345678"
  vm_service_accounts = [
    "murmur-vm@acme-murmur-vms.iam.gserviceaccount.com",
  ]
}
```

```hcl
module "murmur_wif" {
  source = "git::https://github.com/prassoai/terraform-modules.git//modules/aws-wif?ref=f1825c3352f1955715344becbc2aafcda0728738"

  tenant_id = "github_app/12345678"
}
```

Pin to a released tag or an immutable commit, never to a branch. The double
slash (`//`) separates the repository from the module subdirectory.

> **Private-repo access.** While this repository is private, `terraform init`
> must be able to fetch it over git — configure a credential (e.g. an SSH key,
> or `git config --global url."https://<token>@github.com/".insteadOf
> "https://github.com/"`). Once the repo is public-readable this is no longer
> needed.

## Versioning

Releases are tagged `vMAJOR.MINOR.PATCH`. A module's public interface (its
input variables and outputs) is the contract; breaking changes to that contract
bump the major version. The tenant-specific issuer change requires the next
major release; publish it after the corresponding Murmur backend is deployed. Consumers pin to a tag and upgrade deliberately by
moving the `?ref=`.

## Modules

| Module | Cloud | Purpose |
|--------|-------|---------|
| [`gcp-wif`](modules/gcp-wif/) | GCP | Single-tenant WIF pool, provider, service accounts, and IAM that let exactly one Murmur tenant create VMs in the customer's project. |
| [`aws-wif`](modules/aws-wif/) | AWS | Single-tenant OIDC provider and IAM roles that let exactly one Murmur tenant manage EC2 instances in the customer's account. |
| [`gcp-log-source-wif`](modules/gcp-log-source-wif/) | GCP | Federated read access to one Cloud Logging view. |
| [`aws-log-source-wif`](modules/aws-log-source-wif/) | AWS | Federated read access to one CloudWatch Logs group. |

## Install the log catalog records

Both log modules emit an OIDC config, log connection, and log source as YAML.
Expose them from the root configuration containing `module "log_reader"`.

```hcl
output "oidc_config_yaml" {
  value = module.log_reader.oidc_config_yaml
}

output "log_connection_yaml" {
  value = module.log_reader.log_connection_yaml
}

output "log_source_yaml" {
  value = module.log_reader.log_source_yaml
}
```

After applying Terraform, install the records in your Murmur tenant using a
catalog administrator. Set `source_name` to the module's `name` input.

```sh
source_name=payments-audit
terraform output -raw oidc_config_yaml > oidc-config.yaml
terraform output -raw log_connection_yaml > log-connection.yaml
terraform output -raw log_source_yaml > log-source.yaml

murmur set oidc-config "$source_name" -f oidc-config.yaml
murmur set log-connection "$source_name" -f log-connection.yaml
murmur set log-source "$source_name" -f log-source.yaml
```

If you manage your Murmur catalog in Git, add the three YAML documents to that
catalog instead. The workspace and service profile must already exist. From an
agent in that workspace using the authorized profile and a runtime role that
allows log queries and OIDC minting, verify the source with
`murmur logs query payments-audit --since 5m`.
