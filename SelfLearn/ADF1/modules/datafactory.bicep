// Azure Data Factory with the linked services, datasets and pipeline built in ADF Studio.
// Linked services authenticate with the factory's system-assigned managed identity
// (no keys or connection strings stored). main.bicep grants that identity
// 'Storage Blob Data Contributor' on both storage accounts.

param name string
param location string
param tags object = {}

@description('Name of the Blob storage account used by ls_st_orders.')
param blobStorageAccountName string

@description('Name of the ADLS Gen2 storage account used by ls_dl_orders.')
param dataLakeStorageAccountName string

@description('Storage DNS suffix (core.windows.net for public Azure).')
param storageSuffix string = environment().suffixes.storage

resource factory 'Microsoft.DataFactory/factories@2018-06-01' = {
  name: name
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    publicNetworkAccess: 'Enabled'
  }
}

// ---------- Linked services ----------

resource lsBlob 'Microsoft.DataFactory/factories/linkedservices@2018-06-01' = {
  parent: factory
  name: 'ls_st_orders'
  properties: {
    type: 'AzureBlobStorage'
    annotations: []
    typeProperties: {
      // Managed identity auth: service endpoint + account kind, no credential.
      serviceEndpoint: 'https://${blobStorageAccountName}.blob.${storageSuffix}/'
      accountKind: 'StorageV2'
    }
  }
}

resource lsDataLake 'Microsoft.DataFactory/factories/linkedservices@2018-06-01' = {
  parent: factory
  name: 'ls_dl_orders'
  properties: {
    type: 'AzureBlobFS'
    annotations: []
    typeProperties: {
      // No credential = factory managed identity.
      url: 'https://${dataLakeStorageAccountName}.dfs.${storageSuffix}/'
    }
  }
}

// ---------- Datasets ----------

resource dsLanding 'Microsoft.DataFactory/factories/datasets@2018-06-01' = {
  parent: factory
  name: 'ds_landing_order_items'
  properties: {
    type: 'DelimitedText'
    annotations: []
    schema: []
    linkedServiceName: {
      referenceName: lsBlob.name
      type: 'LinkedServiceReference'
    }
    typeProperties: {
      location: {
        type: 'AzureBlobStorageLocation'
        container: 'landing'
        fileName: 'order_items.txt'
      }
      columnDelimiter: ','
      escapeChar: '\\'
      quoteChar: '"'
      firstRowAsHeader: true
    }
  }
}

resource dsRaw 'Microsoft.DataFactory/factories/datasets@2018-06-01' = {
  parent: factory
  name: 'ds_raw_order_items'
  properties: {
    type: 'DelimitedText'
    annotations: []
    schema: []
    linkedServiceName: {
      referenceName: lsDataLake.name
      type: 'LinkedServiceReference'
    }
    typeProperties: {
      location: {
        type: 'AzureBlobFSLocation'
        fileSystem: 'raw'
        fileName: 'order_items.txt'
      }
      columnDelimiter: ','
      escapeChar: '\\'
      quoteChar: '"'
      firstRowAsHeader: true
    }
  }
}

// ---------- Pipelines ----------

resource plLandingToRaw 'Microsoft.DataFactory/factories/pipelines@2018-06-01' = {
  parent: factory
  name: 'pl_order_items_landing_to_raw'
  properties: {
    annotations: []
    activities: [
      {
        name: 'Copy Order Items Landing to Raw'
        type: 'Copy'
        dependsOn: []
        userProperties: []
        policy: {
          timeout: '0.00:10:00'
          retry: 0
          retryIntervalInSeconds: 30
          secureInput: false
          secureOutput: false
        }
        inputs: [
          {
            referenceName: dsLanding.name
            type: 'DatasetReference'
            parameters: {}
          }
        ]
        outputs: [
          {
            referenceName: dsRaw.name
            type: 'DatasetReference'
            parameters: {}
          }
        ]
        typeProperties: {
          source: {
            type: 'DelimitedTextSource'
            storeSettings: {
              type: 'AzureBlobStorageReadSettings'
              recursive: true
              enablePartitionDiscovery: false
            }
            formatSettings: {
              type: 'DelimitedTextReadSettings'
            }
          }
          sink: {
            type: 'DelimitedTextSink'
            storeSettings: {
              type: 'AzureBlobFSWriteSettings'
            }
            formatSettings: {
              type: 'DelimitedTextWriteSettings'
              quoteAllText: true
              fileExtension: '.txt'
            }
          }
          enableStaging: false
          translator: {
            type: 'TabularTranslator'
            typeConversion: true
            typeConversionSettings: {
              allowDataTruncation: true
              treatBooleanAsNumber: false
            }
          }
        }
      }
    ]
  }
}

// Triggers: none configured in the source factory. Add them here, e.g.
// resource trg 'Microsoft.DataFactory/factories/triggers@2018-06-01' = { ... }

output id string = factory.id
output name string = factory.name
output principalId string = factory.identity.principalId
