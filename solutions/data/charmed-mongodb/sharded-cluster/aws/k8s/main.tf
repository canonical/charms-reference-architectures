# Copyright 2026 Canonical Ltd.
# See LICENSE file for licensing details.

# Juju credentials are provided through the provider environment variables.
provider "juju" {}

# MongoDB models
resource "juju_model" "config_server" {
  name       = var.models.config_server
  credential = var.model_config.credential
  cloud {
    name = var.model_config.cloud
  }
}

# Dynamic shard models - creates one model per shard using centralized model names
resource "juju_model" "shards" {
  for_each = {
    for i, shard in var.shards : i => {
      name         = var.models.shards[i]
      shard_config = shard
    }
  }

  name       = each.value.name
  credential = var.model_config.credential
  cloud {
    name = var.model_config.cloud
  }
}

module "cos" {
  source = "git::https://github.com/canonical/observability-stack//terraform/cos-lite?ref=tf-cos-lite-3.0.2"
  model = {
    name       = var.cos.model_name
    credential = var.cos.credential
    cloud = {
      name = var.cos.cloud
    }
  }
  risk = var.cos.risk
  grafana = {
    storage_directives = var.cos.grafana_storage_directives
  }
  loki = {
    storage_directives = var.cos.loki_storage_directives
  }
  prometheus = {
    storage_directives = var.cos.prometheus_storage_directives
  }
}

# Self-signed certificates for MongoDB (in config-server model)
module "self_signed_certificates" {
  source = "git::https://github.com/canonical/self-signed-certificates-operator//terraform?ref=main"

  model_uuid  = juju_model.config_server.uuid
  app_name    = var.self_signed_certificates.app_name
  base        = var.self_signed_certificates.base
  channel     = var.self_signed_certificates.channel
  revision    = var.self_signed_certificates.revision
  config      = var.self_signed_certificates.config
  constraints = var.self_signed_certificates.constraints
  units       = var.self_signed_certificates.units
}

# Certificates offer meant to be used by the shards
resource "juju_offer" "certificates" {
  application_name = module.self_signed_certificates.app_name
  endpoints        = ["certificates"]
  model_uuid       = juju_model.config_server.uuid
}

module "mongodb_sharded_cluster" {
  source = "git::https://github.com/canonical/mongodb-k8s-operator//terraform/product/sharded_cluster?ref=8/edge"

  config_server = merge(var.config_server, {
    model_uuid = juju_model.config_server.uuid
  })
  mongos = merge(var.mongos, {
    model_uuid = juju_model.config_server.uuid
  })
  shards = [
    for i, shard in var.shards : merge(shard, {
      model_uuid = juju_model.shards[i].uuid
    })
  ]
  data_integrator = merge(var.data_integrator, {
    model_uuid = juju_model.config_server.uuid
  })
  backups_integrator = var.s3_integrator == null ? null : {
    storage_type = "s3"
    config       = var.s3_integrator.config
    channel      = var.s3_integrator.channel
    base         = var.s3_integrator.base
    revision     = var.s3_integrator.revision
    constraints  = var.s3_integrator.constraints
    machines     = var.s3_integrator.machines
    model_uuid   = juju_model.config_server.uuid
  }
  client_certificates_integration = {
    name       = module.self_signed_certificates.app_name
    endpoint   = "certificates"
    model_uuid = juju_model.config_server.uuid
    url        = juju_offer.certificates.url
  }
  peer_certificates_integration = {
    name       = module.self_signed_certificates.app_name
    endpoint   = "certificates"
    model_uuid = juju_model.config_server.uuid
    url        = juju_offer.certificates.url
  }
  grafana_dashboard_integration = {
    name       = module.cos.components.grafana.app_name
    endpoint   = module.cos.components.grafana.requires.grafana_dashboard
    model_uuid = module.cos.model_uuid
    url        = module.cos.offers.grafana_dashboards.url
  }
  metrics_endpoint_integration = {
    name       = module.cos.components.prometheus.app_name
    endpoint   = module.cos.components.prometheus.requires.metrics_endpoint
    model_uuid = module.cos.model_uuid
    url        = module.cos.offers.prometheus_metrics_endpoint.url
  }
  logging_integration = {
    name       = module.cos.components.loki.app_name
    endpoint   = module.cos.components.loki.provides.logging
    model_uuid = module.cos.model_uuid
    url        = module.cos.offers.loki_logging.url
  }
  ldap_integration = var.ldap_integration == null ? null : {
    kind = "offer"
    url  = var.ldap_integration.url
  }
  ldap_certificate_transfer_integration = var.ldap_certificate_transfer_integration == null ? null : {
    kind = "offer"
    url  = var.ldap_certificate_transfer_integration.url
  }
  oauth_integration = var.oauth_integration == null ? null : {
    kind = "offer"
    url  = var.oauth_integration.url
  }
  oauth_certificate_transfer_integration = var.oauth_certificate_transfer_integration == null ? null : {
    kind = "offer"
    url  = var.oauth_certificate_transfer_integration.url
  }
  vault_kv_integration = var.vault_kv_integration == null ? null : {
    kind = "offer"
    url  = var.vault_kv_integration.url
  }

  s3_access_key                                   = var.s3_access_key
  s3_secret_key                                   = var.s3_secret_key
  s3_secret_version                               = var.s3_secret_version
  s3_secret_uri                                   = var.s3_secret_uri
  config_server_tls_client_private_key            = var.config_server_tls_client_private_key
  config_server_tls_client_private_key_version    = var.config_server_tls_client_private_key_version
  config_server_tls_client_private_key_secret_uri = var.config_server_tls_client_private_key_secret_uri
  config_server_tls_peer_private_key              = var.config_server_tls_peer_private_key
  config_server_tls_peer_private_key_version      = var.config_server_tls_peer_private_key_version
  config_server_tls_peer_private_key_secret_uri   = var.config_server_tls_peer_private_key_secret_uri
  logging_config                                  = var.logging_config

  depends_on = [
    module.self_signed_certificates
  ]
}
