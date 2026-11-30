using './main.bicep'

// Populate all eight Stage 1 handoff values in an ignored private copy.
param location = 'swedencentral'
param workload = 'ai'
param env = 'prod'
param regionCode = 'swc'
param instance = '01'
param namingMode = 'normalized'
param tags = { managedBy: 'bicep' }
param existingVnetResourceId = '/subscriptions/<subscriptionId>/resourceGroups/<resourceGroup>/providers/Microsoft.Network/virtualNetworks/<vnetName>'
param vnetAddressPrefix = '10.77.0.0/23'
param agentSubnetName = 'agent-subnet'
param peSubnetName = 'pe-subnet'
param agentSubnetPrefix = '10.77.0.0/24'
param peSubnetPrefix = '10.77.1.0/26'
param aiSearchResourceId = '/subscriptions/<subscriptionId>/resourceGroups/<resourceGroup>/providers/Microsoft.Search/searchServices/<searchName>'
param azureStorageAccountResourceId = '/subscriptions/<subscriptionId>/resourceGroups/<resourceGroup>/providers/Microsoft.Storage/storageAccounts/<storageName>'
param azureCosmosDBAccountResourceId = '/subscriptions/<subscriptionId>/resourceGroups/<resourceGroup>/providers/Microsoft.DocumentDB/databaseAccounts/<cosmosName>'
param dnsZonesSubscriptionId = '<subscriptionId>'
param existingDnsZoneResourceIds = {
  'privatelink.search.windows.net': '/subscriptions/<subscriptionId>/resourceGroups/<dnsResourceGroup>/providers/Microsoft.Network/privateDnsZones/privatelink.search.windows.net'
  'privatelink.blob.core.windows.net': '/subscriptions/<subscriptionId>/resourceGroups/<dnsResourceGroup>/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net'
  'privatelink.documents.azure.com': '/subscriptions/<subscriptionId>/resourceGroups/<dnsResourceGroup>/providers/Microsoft.Network/privateDnsZones/privatelink.documents.azure.com'
}
param modelName = 'gpt-4.1'
param modelFormat = 'OpenAI'
param modelVersion = '2025-04-14'
param modelSkuName = 'GlobalStandard'
param modelCapacity = 30
param firewallPrivateIp = ''
param searchDisableLocalAuth = true
param searchSemanticSearch = 'disabled'
param storageAllowSharedKeyAccess = false
param storageNetworkAclBypass = 'None'
param cosmosDisableLocalAuth = true
param cosmosBackupIntervalInMinutes = 240
param cosmosBackupRetentionInHours = 24
param cosmosBackupStorageRedundancy = 'Geo'
