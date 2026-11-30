using './prerequisites.bicep'
extends './prerequisites.bicepparam'

param env = 'dev'
param vnetAddressPrefix = '10.78.0.0/23'
param agentSubnetPrefix = '10.78.0.0/24'
param peSubnetPrefix = '10.78.1.0/26'
param searchReplicaCount = 1
param storageSkuName = 'Standard_LRS'
param cosmosBackupStorageRedundancy = 'Local'
