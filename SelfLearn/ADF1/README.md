# ADF1: rg-orders-vsps-ae-001 as code

Infrastructure-as-code for the `rg-orders-vsps-ae-001` resource group (Visual Studio Professional subscription, Australia East).
It was captured from the live resources on 2026-12-08 and covers what was built in the portal and in ADF Studio.

## What's deployed

| Resource | Name | Notes |
|---|---|---|
| Data Factory | `adf-orders-vsps-ae` | System-assigned managed identity, public network access on, no Git integration |
| Storage account (Blob) | `storders0100` | StorageV2, Standard_LRS, Cool, container `landing` |
| Storage account (ADLS Gen2) | `dlorders0100` | StorageV2, Standard_LRS, Cool, hierarchical namespace, file systems `raw`, `cleansed`, `structured`, `analytics` |

Both storage accounts use TLS 1.2, block public blob access, and keep soft delete for 7 days on blobs, containers and file shares.

**Data Factory content (from ADF Studio):**

- Linked services: `ls_st_orders` (Azure Blob Storage, `storders0100`) and `ls_dl_orders` (ADLS Gen2, `dlorders0100`).
- Datasets: `ds_landing_order_items` (CSV at `landing/order_items.txt`) and `ds_raw_order_items` (CSV at `raw/order_items.txt`).
- Pipeline: `pl_order_items_landing_to_raw`, which has one Copy activity from landing to raw.
- Triggers, data flows, self-hosted IRs and global parameters: none (the default AutoResolve IR is used).

## Files

```
ADF1/
├── main.bicep              # Entry point: storage accounts, Data Factory, RBAC
├── main.parameters.json    # Parameter values matching the current environment
├── modules/
│   ├── storage.bicep       # Storage account + blob/file services + containers
│   └── datafactory.bicep   # Factory, linked services, datasets, pipelines
└── deploy.ps1              # PowerShell (Az module) deployment script
```

## Deploy

Prerequisites: the Az PowerShell module (`Install-Module Az -Scope CurrentUser`), the Bicep CLI (`winget install -e --id Microsoft.Bicep`), and Owner (or Contributor + User Access Administrator) on the resource group.

```powershell
cd SelfLearn/ADF1
./deploy.ps1 -WhatIfOnly          # validate + preview changes, deploy nothing
./deploy.ps1                      # validate, preview, confirm, deploy
./deploy.ps1 -Force               # deploy without the confirmation prompt
```

To deploy a copy elsewhere, copy `main.parameters.json`, give the storage accounts new globally unique names, and run:

```powershell
./deploy.ps1 -ResourceGroupName rg-orders-vsps-ae-002 -ParameterFile ./main.parameters.copy.json
```

## Differences from the portal-built version

- **Linked service authentication.** In ADF Studio the two linked services were created with storage account keys, which are stored as an encrypted credential inside the factory. The templates keep no keys. The linked services authenticate with the factory's **managed identity**, and `main.bicep` grants that identity *Storage Blob Data Contributor* on both accounts. If you deploy over the existing resource group, the live linked services switch to managed identity, and the pipeline keeps working once the role assignments have propagated (a few minutes). Set `assignAdfStorageRoles` to `false` if you'd rather manage RBAC yourself.
- **API versions.** The templates use stable API versions (Storage `2023-05-01`, Data Factory `2018-06-01`) rather than the preview versions the portal export used.

## Keeping it in sync

If you change the factory in ADF Studio, update `modules/datafactory.bicep` to match. Another option is to connect the factory to this repo through ADF Studio's *Manage → Git configuration*, so that ADF Studio saves its JSON here automatically.
