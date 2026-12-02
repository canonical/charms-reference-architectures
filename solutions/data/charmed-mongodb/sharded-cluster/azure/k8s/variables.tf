# Copyright 2026 Canonical Ltd.
# See LICENSE file for licensing details.

variable "model_config" {
  description = "Configuration for Juju models."
  type = object({
    cloud      = optional(string, "k8s")
    credential = optional(string, "k8s")
  })
  default = {}
}

variable "models" {
  description = "Names of the Kubernetes models used for the MongoDB deployment. The number of shard models must match the number of shards configured."
  type = object({
    config_server = optional(string, "mongodb-config")
    shards        = optional(list(string), ["mongodb-shard-one", "mongodb-shard-two"])
  })
  default = {}

  validation {
    condition     = length(var.models.shards) >= 1
    error_message = "At least one shard model must be configured."
  }

  validation {
    condition     = length(distinct(concat([var.models.config_server], var.models.shards))) == length(var.models.shards) + 1
    error_message = "All model names (config server and shards) must be unique."
  }
}

variable "cos" {
  description = "Configuration for the Charmed Observability Stack. Storage defaults are intended for testing and must be sized before production deployment."
  type = object({
    model_name                    = optional(string, "cos")
    cloud                         = optional(string, "k8s")
    credential                    = optional(string, "k8s")
    risk                          = optional(string, "stable")
    grafana_storage_directives    = optional(map(string), { database = "1G" })
    loki_storage_directives       = optional(map(string), { active-index-directory = "1G", loki-chunks = "1G" })
    prometheus_storage_directives = optional(map(string), { database = "1G" })
  })
  default = {}
}

variable "config_server" {
  description = "MongoDB config-server application configuration."
  type = object({
    app_name    = optional(string, "config-server")
    base        = optional(string, "ubuntu@24.04")
    channel     = optional(string, "8/stable")
    config      = optional(map(string), { "role" : "config-server" })
    constraints = optional(string, "arch=amd64")
    expose = optional(list(object({
      cidrs     = optional(string)
      endpoints = optional(string)
    })), [])
    revision           = optional(number, null)
    storage_directives = optional(map(string), {})
    units              = optional(number, 3)
  })
  default = {}
}

variable "mongos" {
  description = "Mongos application configuration."
  type = object({
    app_name    = optional(string, "mongos")
    base        = optional(string, "ubuntu@24.04")
    channel     = optional(string, "8/stable")
    config      = optional(map(string), {})
    constraints = optional(string, "arch=amd64")
    revision    = optional(number, null)
    units       = optional(number, 3)
  })
  default = {}
}

variable "shards" {
  description = "Configuration for MongoDB shards. Each shard will be deployed in the corresponding model from models.shards (matched by index)."
  type = list(object({
    app_name    = string
    base        = optional(string, "ubuntu@24.04")
    channel     = optional(string, "8/stable")
    config      = optional(map(string), { "role" : "shard" })
    constraints = optional(string, "arch=amd64")
    expose = optional(list(object({
      cidrs     = optional(string)
      endpoints = optional(string)
    })), [])
    revision           = optional(number, null)
    storage_directives = optional(map(string), {})
    units              = optional(number, 3)
  }))
  default = [
    { app_name = "shard-one" },
    { app_name = "shard-two" },
  ]

  validation {
    condition     = length(var.shards) >= 1
    error_message = "At least one shard must be configured."
  }

  validation {
    condition     = length(distinct([for shard in var.shards : shard.app_name])) == length(var.shards)
    error_message = "Each shard must have a unique application name."
  }
}

variable "data_integrator" {
  description = "Data-integrator configuration. It is deployed in the config-server model."
  type = object({
    app_name    = optional(string, "data-integrator")
    base        = optional(string, "ubuntu@24.04")
    channel     = optional(string, "latest/stable")
    config      = optional(map(string), { "database-name" : "test", "extra-user-roles" : "admin" })
    constraints = optional(string, "arch=amd64")
    endpoint_bindings = optional(set(object({
      space    = string
      endpoint = optional(string)
    })), [])
    machines           = optional(set(string), [])
    revision           = optional(number, null)
    storage_directives = optional(map(string), {})
    units              = optional(number, 1)
  })
  default = {}
}

variable "s3_integrator" {
  description = "Optional S3-compatible backup integrator configuration."
  type = object({
    base        = optional(string, "ubuntu@24.04")
    channel     = optional(string, "2/stable")
    config      = map(string)
    constraints = optional(string, "arch=amd64")
    machines    = optional(set(string), [])
    revision    = optional(number, null)
  })
  default = null

  validation {
    condition     = var.s3_integrator == null || length(var.s3_integrator.machines) <= 1
    error_message = "The backup integrator can be placed on at most one machine."
  }
}

variable "self_signed_certificates" {
  description = "Self-signed-certificates application configuration for MongoDB TLS."
  type = object({
    app_name    = optional(string, "self-signed-certificates")
    base        = optional(string, "ubuntu@24.04")
    channel     = optional(string, "1/stable")
    config      = optional(map(string), { ca-common-name = "MongoDB CA" })
    constraints = optional(string, "arch=amd64")
    revision    = optional(number, null)
    units       = optional(number, 1)
  })
  default = {}
}

# Integration variables

variable "oauth_integration" {
  description = "Optional existing OIDC offer. May be configured on its own, or together with oauth_certificate_transfer_integration when the issuer's TLS certificate is not publicly trusted."
  type = object({
    url = string
  })
  default = null

  validation {
    condition     = var.oauth_integration == null ? true : var.oauth_integration.url != ""
    error_message = "oauth_integration.url must not be empty."
  }
}

variable "oauth_certificate_transfer_integration" {
  description = "Optional existing OIDC/OAuth certificate transfer offer, for when the issuer's TLS certificate is not publicly trusted. Requires oauth_integration to also be set."
  type = object({
    url = string
  })
  default = null

  validation {
    condition     = var.oauth_certificate_transfer_integration == null ? true : var.oauth_certificate_transfer_integration.url != ""
    error_message = "oauth_certificate_transfer_integration.url must not be empty."
  }

  validation {
    condition     = var.oauth_certificate_transfer_integration == null || var.oauth_integration != null
    error_message = "oauth_certificate_transfer_integration requires oauth_integration to also be set."
  }
}

variable "ldap_integration" {
  description = "Optional existing LDAP offer. Must be configured together with ldap_certificate_transfer_integration."
  type = object({
    url = string
  })
  default = null

  validation {
    condition     = var.ldap_integration == null ? true : var.ldap_integration.url != ""
    error_message = "ldap_integration.url must not be empty."
  }
}

variable "ldap_certificate_transfer_integration" {
  description = "Optional existing LDAP certificate transfer offer. Must be configured together with ldap_integration."
  type = object({
    url = string
  })
  default = null

  validation {
    condition     = var.ldap_certificate_transfer_integration == null ? true : var.ldap_certificate_transfer_integration.url != ""
    error_message = "ldap_certificate_transfer_integration.url must not be empty."
  }
}

variable "vault_kv_integration" {
  description = "Optional existing Vault KV offer for MongoDB encryption at rest."
  type = object({
    url = string
  })
  default = null

  validation {
    condition     = var.vault_kv_integration == null ? true : var.vault_kv_integration.url != ""
    error_message = "vault_kv_integration.url must not be empty."
  }
}

# Configuration variables

variable "s3_access_key" {
  description = "s3 access key. Supply through TF_VAR_s3_access_key at plan and apply. Warning: passing credentials through -var may expose them in shell history."
  type        = string
  sensitive   = true
  ephemeral   = true
  default     = null
}

variable "s3_secret_key" {
  description = "s3 secret key. Supply through TF_VAR_s3_secret_key at plan and apply. Warning: passing credentials through -var may expose them in shell history."
  type        = string
  sensitive   = true
  ephemeral   = true
  default     = null
}

variable "s3_secret_version" {
  description = "0 creates no secret. 1 creates it. Increment to rotate. Ignored when s3_secret_uri is set."
  type        = number
  default     = 0

  validation {
    condition     = var.s3_secret_uri != null || var.s3_secret_version == 0 || var.s3_integrator != null
    error_message = "s3_secret_version requires s3_integrator unless s3_secret_uri is set."
  }
}

variable "s3_secret_uri" {
  description = "URI of an existing Juju secret in the consuming application's model. Takes priority over credentials and s3_secret_version."
  type        = string
  default     = null

  validation {
    condition     = var.s3_secret_uri == null || startswith(coalesce(var.s3_secret_uri, "-"), "secret:")
    error_message = "s3_secret_uri must be a Juju secret URI starting with 'secret:'."
  }
}

variable "config_server_tls_client_private_key" {
  description = "config server tls client private key. Supply through TF_VAR_config_server_tls_client_private_key at plan and apply. Warning: passing credentials through -var may expose them in shell history."
  type        = string
  sensitive   = true
  ephemeral   = true
  default     = null
}

variable "config_server_tls_client_private_key_version" {
  description = "0 creates no secret. 1 creates it. Increment to rotate. Ignored when config_server_tls_client_private_key_secret_uri is set."
  type        = number
  default     = 0
}

variable "config_server_tls_client_private_key_secret_uri" {
  description = "URI of an existing Juju secret in the consuming application's model. Takes priority over credentials and config_server_tls_client_private_key_version."
  type        = string
  default     = null

  validation {
    condition     = var.config_server_tls_client_private_key_secret_uri == null || startswith(coalesce(var.config_server_tls_client_private_key_secret_uri, "-"), "secret:")
    error_message = "config_server_tls_client_private_key_secret_uri must be a Juju secret URI starting with 'secret:'."
  }
}


variable "config_server_tls_peer_private_key" {
  description = "config server tls peer private key. Supply through TF_VAR_config_server_tls_peer_private_key at plan and apply. Warning: passing credentials through -var may expose them in shell history."
  type        = string
  sensitive   = true
  ephemeral   = true
  default     = null
}

variable "config_server_tls_peer_private_key_version" {
  description = "0 creates no secret. 1 creates it. Increment to rotate. Ignored when config_server_tls_peer_private_key_secret_uri is set."
  type        = number
  default     = 0
}

variable "config_server_tls_peer_private_key_secret_uri" {
  description = "URI of an existing Juju secret in the consuming application's model. Takes priority over credentials and config_server_tls_peer_private_key_version."
  type        = string
  default     = null

  validation {
    condition     = var.config_server_tls_peer_private_key_secret_uri == null || startswith(coalesce(var.config_server_tls_peer_private_key_secret_uri, "-"), "secret:")
    error_message = "config_server_tls_peer_private_key_secret_uri must be a Juju secret URI starting with 'secret:'."
  }
}

variable "logging_config" {
  description = "Logging configuration used by the MongoDB sharded-cluster module."
  type        = string
  default     = "<root>=INFO"
}
