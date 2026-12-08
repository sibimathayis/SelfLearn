// rg-orders-vsps-ae-001: Data Factory + Blob storage + ADLS Gen2.
// Deploy at resource-group scope (see deploy.ps1).

targetScope = 'resourceGroup'

@description('Azure region for all resources.')
param location string = resourceGroup().location

@description('Data Factory name.')
param dataFactoryName string = 'adf-orders-vsps-ae'

@description('Blob storage account (landing zone).')
param blobStorageAccountName string = 'storders0100'

@description('Containers in the Blob storage account.')
param blobContainers array = [
  'landing'
]

@description('ADLS Gen2 storage account (data lake).')
param dataLakeStorageAccountName string = 'dlorders0100'

@description('File systems (containers) in the data lake.')
param dataLakeContainers array = [
  'raw'
  'cleansed'
  'structured'
  'analytics'
]

@allowed([ 'Standard_LRS', 'Standard_ZRS', 'Standard_GRS', 'Standard_RAGRS' ])
param storageSkuName string = 'Standard_LRS'

@allowed([ 'Hot', 'Cool', 'Cold' ])
param storageAccessTier string = 'Cool'

@description('Grant the Data Factory managed identity Storage Blob Data Contributor on both accounts.')
param assignAdfStorageRoles bool = true

param tags object = {}

module blobStorage 'modules/storage.bicep' = {
  name: 'blob-${blobStorageAccountName}'
  params: {
    name: blobStorageAccountName
    location: location
    isHnsEnabled: false
    skuName: storageSkuName
    accessTier: storageAccessTier
    containerNames: blobContainers
    tags: tags
  }
}

module dataLake 'modules/storage.bicep' = {
  name: 'adls-${dataLakeStorageAccountName}'
  params: {
    name: dataLakeStorageAccountName
    location: location
    isHnsEnabled: true
    skuName: storageSkuName
    accessTier: storageAccessTier
    containerNames: dataLakeContainers
    tags: tags
  }
}

module adf 'modules/datafactory.bicep' = {
  name: 'adf-${dataFactoryName}'
  params: {
    name: dataFactoryName
    location: location
    blobStorageAccountName: blobStorage.outputs.name
    dataLakeStorageAccountName: dataLake.outputs.name
    tags: tags
  }
}

// ---------- RBAC: ADF managed identity -> storage ----------

var storageBlobDataContributorRoleId = subscriptionResourceId(
  'Microsoft.Authorization/roleDefinitions',
  'ba92f5b4-2d11-453d-a403-e96b0029c9fe'
)

resource blobAccountRef 'Microsoft.Storage/storageAccounts@2023-05-01' existing = {
  name: blobStorageAccountName
}

resource dataLakeAccountRef 'Microsoft.Storage/storageAccounts@2023-05-01' existing = {
  name: dataLakeStorageAccountName
}

resource adfBlobRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (assignAdfStorageRoles) {
  name: guid(blobAccountRef.id, dataFactoryName, storageBlobDataContributorRoleId)
  scope: blobAccountRef
  properties: {
    roleDefinitionId: storageBlobDataContributorRoleId
    principalId: adf.outputs.principalId
    principalType: 'ServicePrincipal'
  }
}

resource adfDataLakeRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (assignAdfStorageRoles) {
  name: guid(dataLakeAccountRef.id, dataFactoryName, storageBlobDataContributorRoleId)
  scope: dataLakeAccountRef
  properties: {
    roleDefinitionId: storageBlobDataContributorRoleId
    principalId: adf.outputs.principalId
    principalType: 'ServicePrincipal'
  }
}

output dataFactoryId string = adf.outputs.id
output dataFactoryPrincipalId string = adf.outputs.principalId
output blobStorageAccountId string = blobStorage.outputs.id
output dataLakeStorageAccountId string = dataLake.outputs.id
