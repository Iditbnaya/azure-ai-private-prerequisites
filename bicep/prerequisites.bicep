targetScope = 'resourceGroup'

import { namingStem, checkedResourceId } from 'modules-network-secured/deployment-functions.bicep'

@description('Select the actual VNet and data-service region. Confirm regional SKU, model and quota availability before deployment.')
@allowed([
  'australiaeast'
  'brazilsouth'
  'canadaeast'
  'eastus'
  'eastus2'
  'francecentral'
  'germanywestcentral'
  'italynorth'
  'japaneast'
  'koreacentral'
  'norwayeast'
  'polandcentral'
  'southafricanorth'
  'southcentralus'
  'southindia'
  'spaincentral'
  'swedencentral'
  'switzerlandnorth'
  'uaenorth'
  'uksouth'
  'westeurope'
  'westus'
  'westus3'
])
param location string
@minLength(1)
@maxLength(6)
param workload string = 'ai'
@allowed(['dev', 'test', 'prod'])
param env string = 'prod'
@description('Approved short region token used in names, for example weu.')
@minLength(1)
@maxLength(6)
param regionCode string = 'region'
@minLength(2)
@maxLength(2)
param instance string = '01'
@allowed(['normalized', 'legacy'])
param namingMode string = 'normalized'
@description('Additional policy tags. Workload, environment, region and instance tags are enforced by the template.')
param tags object = {}
var resourceTags = union(tags, { workload: workload, environment: env, region: location, instance: instance })
var stem = namingStem(workload, env, regionCode, instance)

@description('Legacy naming inputs, used only with namingMode = legacy.')
@minLength(1)
@maxLength(7)
param resourcePrefix string = 'ailab'
@minLength(2)
@maxLength(2)
param nameSuffix string = '01'
param vnetName string = namingMode == 'legacy'
  ? 'vnet-ai-lab-01'
  : 'vnet-${namingStem(workload, env, regionCode, instance)}'
@description('Legacy same-RG reuse switch. Prefer existingVnetResourceId for explicit cross-scope reuse.')
param useExistingVnet bool = false
param existingVnetResourceId string = ''
param vnetAddressPrefix string = '10.77.0.0/23'
param agentSubnetName string = 'agent-subnet'
param peSubnetName string = 'pe-subnet'
param agentSubnetPrefix string = '10.77.0.0/24'
param peSubnetPrefix string = '10.77.1.0/26'
param firewallPrivateIp string = ''

param aiSearchName string = namingMode == 'legacy'
  ? toLower('srch-${resourcePrefix}-${uniqueString(resourceGroup().id)}-${nameSuffix}')
  : 'srch-${namingStem(workload, env, regionCode, instance)}'
param azureStorageName string = namingMode == 'legacy'
  ? toLower('st${resourcePrefix}${uniqueString(resourceGroup().id)}${nameSuffix}')
  : 'st${replace(namingStem(workload, env, regionCode, instance), '-', '')}'
param cosmosDBName string = namingMode == 'legacy'
  ? toLower('cosmos-${resourcePrefix}-${uniqueString(resourceGroup().id)}-${nameSuffix}')
  : 'cosmos-${namingStem(workload, env, regionCode, instance)}'
@description('Optional full ARM IDs for BYO services. Existing services are referenced without modification.')
param aiSearchResourceId string = ''
param azureStorageAccountResourceId string = ''
param azureCosmosDBAccountResourceId string = ''
@minValue(1)
@maxValue(12)
param searchReplicaCount int = 3
@allowed([1, 2, 3, 4, 6, 12])
param searchPartitionCount int = 1
@allowed(['basic', 'standard', 'standard2', 'standard3', 'storage_optimized_l1', 'storage_optimized_l2'])
param searchSkuName string = 'standard'
param searchDisableLocalAuth bool = true
@allowed(['disabled', 'free', 'standard'])
param searchSemanticSearch string = 'disabled'
@allowed(['Standard_LRS', 'Standard_ZRS', 'Standard_GRS', 'Standard_RAGRS', 'Standard_GZRS', 'Standard_RAGZRS'])
param storageSkuName string = 'Standard_ZRS'
param storageAllowSharedKeyAccess bool = false
@allowed([
  'None'
  'AzureServices'
  'Logging'
  'Metrics'
  'Logging, Metrics'
  'AzureServices, Logging'
  'AzureServices, Metrics'
  'AzureServices, Logging, Metrics'
])
param storageNetworkAclBypass string = 'None'
param cosmosZoneRedundant bool = false
param cosmosDisableLocalAuth bool = true
@minValue(60)
@maxValue(1440)
param cosmosBackupIntervalInMinutes int = 240
@minValue(8)
@maxValue(720)
param cosmosBackupRetentionInHours int = 24
@allowed(['Geo', 'Local', 'Zone'])
param cosmosBackupStorageRedundancy string = 'Geo'

@description('All required DNS zones must reside in this subscription. Empty resolves to the deployment subscription.')
param dnsZonesSubscriptionId string = ''
@description('RG for newly created DNS zones. It must already exist.')
param dnsZoneResourceGroupName string = resourceGroup().name
@description('Map of required zone FQDNs to full existing private DNS zone ARM IDs.')
param existingDnsZoneResourceIds object = {}
@description('Legacy FQDN-to-RG mapping. Full IDs take precedence but must agree with this mapping if both are supplied.')
param existingDnsZones object = {}
@description('Exact existing link names, keyed by zone FQDN, when migrating older deployments.')
param dnsZoneLinkNames object = {}
@description('Prepare Foundry DNS zones in Stage 1 as well as the three data zones.')
param includeAiDnsZones bool = false
var dnsZoneNames = concat(
  [
    'privatelink.search.windows.net'
    'privatelink.blob.${environment().suffixes.storage}'
    'privatelink.documents.azure.com'
  ],
  includeAiDnsZones
    ? [
        'privatelink.services.ai.azure.com'
        'privatelink.openai.azure.com'
        'privatelink.cognitiveservices.azure.com'
      ]
    : []
)
var dnsSubscription = empty(dnsZonesSubscriptionId) ? subscription().subscriptionId : dnsZonesSubscriptionId
var vnetId = checkedResourceId(existingVnetResourceId, 'Microsoft.Network/virtualNetworks')
var reuseVnet = useExistingVnet || !empty(vnetId)
var vnetParts = split(vnetId, '/')

module vnet 'modules-network-secured/network-agent-vnet.bicep' = {
  name: 'network-${uniqueString(resourceGroup().id, stem)}'
  params: {
    location: location
    vnetName: empty(vnetId) ? vnetName : last(vnetParts)
    useExistingVnet: reuseVnet
    existingVnetSubscriptionId: empty(vnetId) ? subscription().subscriptionId : vnetParts[2]
    existingVnetResourceGroupName: empty(vnetId) ? resourceGroup().name : vnetParts[4]
    vnetAddressPrefix: vnetAddressPrefix
    agentSubnetName: agentSubnetName
    peSubnetName: peSubnetName
    agentSubnetPrefix: agentSubnetPrefix
    peSubnetPrefix: peSubnetPrefix
    firewallPrivateIp: firewallPrivateIp
    routeTableName: namingMode == 'legacy' ? '' : 'rt-agent-${stem}'
    tags: resourceTags
  }
}

module validateExistingResources 'modules-network-secured/validate-existing-resources.bicep' = {
  name: 'validate-data-${stem}'
  params: {
    aiSearchResourceId: aiSearchResourceId
    azureStorageAccountResourceId: azureStorageAccountResourceId
    azureCosmosDBAccountResourceId: azureCosmosDBAccountResourceId
  }
}

module data 'modules-network-secured/standard-dependent-resources.bicep' = {
  name: 'data-prerequisites-${stem}'
  params: {
    location: location
    aiSearchName: aiSearchName
    azureStorageName: azureStorageName
    cosmosDBName: cosmosDBName
    aiSearchResourceId: aiSearchResourceId
    azureStorageAccountResourceId: azureStorageAccountResourceId
    cosmosDBResourceId: azureCosmosDBAccountResourceId
    aiSearchExists: !empty(aiSearchResourceId)
    azureStorageExists: !empty(azureStorageAccountResourceId)
    cosmosDBExists: !empty(azureCosmosDBAccountResourceId)
    privateDefaults: true
    searchReplicaCount: searchReplicaCount
    searchPartitionCount: searchPartitionCount
    searchSkuName: searchSkuName
    searchDisableLocalAuth: searchDisableLocalAuth
    searchSemanticSearch: searchSemanticSearch
    sku: { name: storageSkuName }
    storageAllowSharedKeyAccess: storageAllowSharedKeyAccess
    storageNetworkAclBypass: storageNetworkAclBypass
    cosmosZoneRedundant: cosmosZoneRedundant
    cosmosDisableLocalAuth: cosmosDisableLocalAuth
    cosmosBackupIntervalInMinutes: cosmosBackupIntervalInMinutes
    cosmosBackupRetentionInHours: cosmosBackupRetentionInHours
    cosmosBackupStorageRedundancy: cosmosBackupStorageRedundancy
    tags: resourceTags
  }
  dependsOn: [validateExistingResources]
}

module dns 'modules-network-secured/private-dns-zones.bicep' = {
  name: 'dns-prerequisites-${stem}'
  params: {
    zoneNames: dnsZoneNames
    vnetId: vnet.outputs.virtualNetworkId
    dnsZonesSubscriptionId: dnsSubscription
    dnsZoneResourceGroupName: dnsZoneResourceGroupName
    existingDnsZoneResourceIds: existingDnsZoneResourceIds
    existingDnsZones: existingDnsZones
    dnsZoneLinkNames: dnsZoneLinkNames
    tags: resourceTags
  }
}

output existingVnetResourceId string = vnet.outputs.virtualNetworkId
output vnetAddressPrefix string = vnet.outputs.vnetAddressPrefix
output agentSubnetPrefix string = vnet.outputs.agentSubnetPrefix
output peSubnetPrefix string = vnet.outputs.peSubnetPrefix
output aiSearchResourceId string = data.outputs.aiSearchID
output azureStorageAccountResourceId string = data.outputs.azureStorageId
output azureCosmosDBAccountResourceId string = data.outputs.cosmosDBId
output dnsZonesSubscriptionId string = dnsSubscription
