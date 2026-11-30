using './prerequisites.bicep'

// Anonymized fresh prod baseline. Review regional support, global names and cost.
param location = 'swedencentral'
param workload = 'ai'
param env = 'prod'
param regionCode = 'swc'
param instance = '01'
param namingMode = 'normalized'
param tags = { managedBy: 'bicep' }
param vnetAddressPrefix = '10.77.0.0/23'
param agentSubnetPrefix = '10.77.0.0/24'
param peSubnetPrefix = '10.77.1.0/26'
param searchSkuName = 'standard'
param searchReplicaCount = 3
param searchPartitionCount = 1
param searchDisableLocalAuth = true
param searchSemanticSearch = 'disabled'
param storageSkuName = 'Standard_ZRS'
param storageAllowSharedKeyAccess = false
param storageNetworkAclBypass = 'None'
// Enable only after confirming regional availability.
param cosmosZoneRedundant = false
param cosmosDisableLocalAuth = true
param cosmosBackupIntervalInMinutes = 240
param cosmosBackupRetentionInHours = 24
param cosmosBackupStorageRedundancy = 'Geo'
