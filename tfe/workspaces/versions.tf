# =============================================================
# TFE Workspace Management — Provider & Backend
#
# Bootstrap note: the "mycompany-tfe-workspace-mgmt" workspace
# must be created manually in TFE once, then this config
# can manage itself and all other workspaces going forward.
# =============================================================

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    tfe = {
      source  = "hashicorp/tfe"
      version = "~> 0.55"
    }
  }

  # This workspace manages itself — self-referential by design.
  # Auth: set TFE_TOKEN env var or TF_TOKEN_app_terraform_io.
  cloud {
    organization = "mycompany"
    workspaces {
      name = "mycompany-tfe-workspace-mgmt"
    }
  }
}

provider "tfe" {
  organization = var.tfe_organization
}
