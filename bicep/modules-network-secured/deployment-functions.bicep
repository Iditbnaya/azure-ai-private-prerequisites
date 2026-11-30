@export()
func normalizedToken(value string) string =>
  length(trim(value)) > 0 && length(filter(
      range(0, length(trim(value))),
      i => !contains('abcdefghijklmnopqrstuvwxyz0123456789', substring(toLower(trim(value)), i, 1))
    )) == 0
    ? toLower(trim(value))
    : fail('Naming tokens must contain only letters and digits.')

@export()
func namingStem(workload string, env string, region string, instance string) string =>
  '${normalizedToken(workload)}-${normalizedToken(env)}-${normalizedToken(region)}-${normalizedToken(instance)}'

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
