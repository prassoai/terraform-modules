# terraform-modules

Shared Terraform modules that Murmur customers run in **their own cloud
accounts** to onboard onto Murmur. The modules set up federated access for
agent VM placement or for reading logs from selected cloud resources.

## Layout

Modules live under `modules/<name>`, one directory per module:

```
terraform-modules/
└── modules/
    ├── gcp-wif/              GCP VM placement
    ├── aws-wif/              AWS VM placement
    ├── gcp-log-source-wif/   Cloud Logging view access
    └── aws-log-source-wif/   CloudWatch Logs group access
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
| [`gcp-log-source-wif`](modules/gcp-log-source-wif/) | GCP | Federated read access to selected Cloud Logging views. |
| [`aws-log-source-wif`](modules/aws-log-source-wif/) | AWS | Federated read access to selected CloudWatch Logs groups. |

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

The named workspaces and service profile must already exist. Run Terraform in the
root configuration. After reviewing and applying the plan, install the records
as a catalog administrator who can create the records and has
`oidc-config.mint` on the new OIDC config. Set `source_name` to the module's
`name` input.

```sh
terraform init
terraform apply

source_name=payments-audit
terraform output -raw oidc_config_yaml > oidc-config.yaml
terraform output -raw log_connection_yaml > log-connection.yaml
terraform output -raw log_source_yaml > log-source.yaml

murmur set oidc-config "$source_name" < oidc-config.yaml
murmur set log-connection "$source_name" < log-connection.yaml
murmur set log-source "$source_name" < log-source.yaml
```

If you manage your Murmur catalog in Git, add the three YAML documents to that
catalog instead.

The generated source grants `log-source.use` to the selected service profile.
If an agent borrows that profile, it uses the profile's OIDC identity, and the
agent owner still needs `log-source.use` on the source. Grant it to the owner
directly or through a group or tenant binding. The runtime role must allow log
queries and OIDC minting.

From a running agent in an authorized workspace, query a window that includes
a known log entry.

```sh
murmur logs query payments-audit --since 5m
```

To check the workspace restriction, run the same query with the same service
profile from an agent in a workspace outside the configured set. Expect the
query to be denied.
