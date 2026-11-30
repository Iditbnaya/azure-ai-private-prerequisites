@export()
func checkedResourceName(value string, parameterName string) string =>
  !empty(trim(value)) && value == trim(value)
    ? value
    : fail('${parameterName} requires an explicit resource name without surrounding whitespace.')

func nameCharactersMatch(value string, minimum int, maximum int, characters string) bool =>
  length(value) >= minimum && length(value) <= maximum
    ? empty(filter(range(0, length(value)), i => !contains(characters, substring(value, i, 1))))
    : false

@export()
func checkedSearchName(value string) string =>
  nameCharactersMatch(value, 2, 60, 'abcdefghijklmnopqrstuvwxyz0123456789-') && !contains(take(value, 2), '-') && !endsWith(
      value,
      '-'
    ) && !contains(value, '--')
    ? value
    : fail('aiSearchName must be 2-60 lowercase letters, digits or hyphens. The first two and last characters must be letters or digits; consecutive hyphens are not allowed. Example: ai-search-demo.')

@export()
func checkedStorageName(value string) string =>
  nameCharactersMatch(value, 3, 24, 'abcdefghijklmnopqrstuvwxyz0123456789')
    ? value
    : fail('azureStorageName must be 3-24 lowercase letters or digits, without hyphens, underscores or spaces. Example: staidev123.')

@export()
func checkedCosmosName(value string) string =>
  nameCharactersMatch(value, 3, 44, 'abcdefghijklmnopqrstuvwxyz0123456789-')
    ? value
    : fail('cosmosDBName must be 3-44 lowercase letters, digits or hyphens. Example: cosmos-ai-demo.')

@export()
func checkedFoundryAccountName(value string) string =>
  nameCharactersMatch(value, 2, 64, 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-') && !startsWith(
      value,
      '-'
    ) && !endsWith(value, '-')
    ? value
    : fail('accountName must be 2-64 letters, digits or hyphens and start and end with a letter or digit. It is also used for the custom subdomain. Example: foundry-ai-demo.')

@export()
func checkedProjectName(value string) string =>
  nameCharactersMatch(value, 2, 64, 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.-') && !contains(
      '_.-',
      take(value, 1)
    )
    ? value
    : fail('projectName must be 2-64 letters, digits, underscores, periods or hyphens and start with a letter or digit. Example: agent-project.')

@export()
func checkedCapabilityHostName(value string) string =>
  nameCharactersMatch(value, 1, 255, 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-') && !contains(
      '_-',
      take(value, 1)
    )
    ? value
    : fail('projectCapHost must be 1-255 letters, digits, underscores or hyphens and start with a letter or digit. Example: agent-host.')

@export()
func checkedNetworkName(value string, parameterName string, minimum int, maximum int) string =>
  nameCharactersMatch(value, minimum, maximum, 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.-') && !contains(
      '_.-',
      take(value, 1)
    ) && !endsWith(value, '.') && !endsWith(value, '-')
    ? value
    : fail('${parameterName} must be ${minimum}-${maximum} letters, digits, underscores, periods or hyphens; start with a letter or digit and end with a letter, digit or underscore.')

func validIdParts(parts array, resourceType string) bool =>
  length(parts) == 9
    ? parts[0] == '' && toLower(parts[1]) == 'subscriptions' && !empty(parts[2]) && toLower(parts[3]) == 'resourcegroups' && !empty(parts[4]) && toLower(parts[5]) == 'providers' && toLower('${parts[6]}/${parts[7]}') == toLower(resourceType) && !empty(parts[8])
    : false

@export()
func checkedResourceId(id string, resourceType string) string =>
  empty(id) || validIdParts(split(id, '/'), resourceType)
    ? id
    : fail('Expected a full resource-group-scoped ARM ID for ${resourceType}.')

func ipv4Number(address string) int => reduce(split(address, '.'), 0, (result, octet) => result * 256 + int(octet))

func checkedCidr(prefix string) object =>
  !contains(prefix, ':') && prefix == '${parseCidr(prefix).network}/${parseCidr(prefix).cidr}'
    ? parseCidr(prefix)
    : fail('Use a canonical IPv4 network CIDR, without host bits.')

@export()
func containsCidr(parent string, child string) bool =>
  ipv4Number(checkedCidr(child).network) >= ipv4Number(checkedCidr(parent).network) && ipv4Number(checkedCidr(child).broadcast) <= ipv4Number(checkedCidr(parent).broadcast)

@export()
func overlapsCidr(left string, right string) bool =>
  ipv4Number(checkedCidr(left).network) <= ipv4Number(checkedCidr(right).broadcast) && ipv4Number(checkedCidr(right).network) <= ipv4Number(checkedCidr(left).broadcast)

@export()
func checkedNetwork(vnet string, agent string, pe string) object =>
  containsCidr(vnet, agent) && containsCidr(vnet, pe) && !overlapsCidr(agent, pe) && checkedCidr(agent).cidr <= 27 && checkedCidr(pe).cidr <= 29
    ? {
        vnet: vnet
        agent: agent
        pe: pe
      }
    : fail('Subnets must be disjoint and contained in the VNet; agent must be /27 or larger, PE /29 or larger.')

func checkedDnsId(zoneName string, suppliedId string, legacyResourceGroup string, dnsSubscription string) string =>
  toLower(split(checkedResourceId(suppliedId, 'Microsoft.Network/privateDnsZones'), '/')[2]) == toLower(dnsSubscription) && toLower(last(split(
      suppliedId,
      '/'
    ))) == toLower(zoneName) && (empty(legacyResourceGroup) || toLower(split(suppliedId, '/')[4]) == toLower(legacyResourceGroup))
    ? suppliedId
    : fail('DNS zone ID must match its FQDN, dnsZonesSubscriptionId, and any legacy RG mapping.')

@export()
func dnsZoneId(
  zoneName string,
  suppliedId string,
  legacyResourceGroup string,
  dnsSubscription string,
  defaultResourceGroup string
) string =>
  !empty(suppliedId)
    ? checkedDnsId(zoneName, suppliedId, legacyResourceGroup, dnsSubscription)
    : '/subscriptions/${dnsSubscription}/resourceGroups/${empty(legacyResourceGroup) ? defaultResourceGroup : legacyResourceGroup}/providers/Microsoft.Network/privateDnsZones/${zoneName}'
