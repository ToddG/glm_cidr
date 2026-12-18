import birdie
import gleam/result
import gleam/string
import gleeunit
import gleeunit/should
import glm_cidr/cidr.{Ipv4, Ipv6, NetworkMask, Subnet}

pub fn main() -> Nil {
  gleeunit.main()
}

// ------------------------------------------------------------------
// doc-derived tests
// ------------------------------------------------------------------

pub fn doc_subnet_from_string_test() {
  cidr.subnet_from_string("10.0.0.0/24")
  |> string.inspect
  |> birdie.snap(title: "subnet-from-string-01")
  cidr.subnet_from_string(":::::::/128")
  |> string.inspect
  |> birdie.snap(title: "subnet-from-string-02")
}

pub fn doc_subnet_to_string_test() {
  let s1 = should.be_ok(cidr.subnet_from_string("10.0.0.0/24"))
  let t1 = s1 |> cidr.subnet_to_string
  should.equal(t1, "10.0.0.0/24")

  let s2 = should.be_ok(cidr.subnet_from_string(":::::::/128"))
  let t2 = s2 |> cidr.subnet_to_string
  should.equal(t2, "0:0:0:0:0:0:0:0/128")
}

pub fn doc_ip_address_to_string_test() {
  let a1 = cidr.Ipv4(10, 0, 0, 1)
  should.equal(a1 |> cidr.ip_address_to_string, "10.0.0.1")
  // int.to_base16 renders uppercase
  let a2 = cidr.Ipv6(10, 0, 0, 0, 0, 0, 0, 1)
  should.equal(a2 |> cidr.ip_address_to_string, "A:0:0:0:0:0:0:1")
}

pub fn doc_ip_address_from_string_1_test() {
  let a1 = should.be_ok(cidr.ip_address_from_string("10.0.0.1"))
  a1
  |> string.inspect
  |> birdie.snap(title: "ipv4-address-from-string-01")
}

pub fn doc_ip_address_from_string_2_test() {
  let a2 = should.be_ok(cidr.ip_address_from_string("0:0:0:0:0:0:0:1"))
  a2
  |> string.inspect
  |> birdie.snap(title: "ipv6-address-from-string-01")
}

pub fn doc_next_ipv4_test() {
  let s1 =
    cidr.Subnet(address: cidr.Ipv4(10, 0, 0, 0), netmask: cidr.NetworkMask(24))
  let a1 = cidr.Ipv4(10, 0, 0, 0)
  let r1 = should.be_ok(cidr.next(s1, a1))
  should.equal(r1, cidr.Ipv4(10, 0, 0, 1))
  let a2 = cidr.Ipv4(10, 0, 0, 254)
  let r2 = should.be_ok(cidr.next(s1, a2))
  should.equal(r2, cidr.Ipv4(10, 0, 0, 255))
}

pub fn doc_next_usable_test() {
  let s1 =
    cidr.Subnet(address: cidr.Ipv4(10, 0, 0, 0), netmask: cidr.NetworkMask(24))
  let a1 = cidr.Ipv4(10, 0, 0, 0)
  should.equal(should.be_ok(cidr.next_usable(s1, a1)), cidr.Ipv4(10, 0, 0, 1))

  let a2 = cidr.Ipv4(10, 0, 0, 254)
  should.be_error(cidr.next_usable(s1, a2))
}

pub fn doc_relationship_test() {
  let s1 =
    cidr.Subnet(address: cidr.Ipv4(10, 0, 0, 0), netmask: cidr.NetworkMask(24))
  should.equal(
    should.be_ok(cidr.relationship(s1, cidr.Ipv4(10, 0, 0, 0))),
    cidr.AddressIsInsideSubnet,
  )
  should.equal(
    should.be_ok(cidr.relationship(s1, cidr.Ipv4(10, 0, 0, 255))),
    cidr.AddressIsInsideSubnet,
  )
  should.equal(
    should.be_ok(cidr.relationship(s1, cidr.Ipv4(11, 0, 0, 255))),
    cidr.AddressIsOutsideSubnet,
  )
}

pub fn doc_metadata_test() {
  let s1 =
    cidr.Subnet(address: cidr.Ipv4(10, 0, 0, 0), netmask: cidr.NetworkMask(24))
  let m1 = should.be_ok(cidr.metadata(s1))
  should.equal(
    m1,
    cidr.SubnetMetadata(
      network: cidr.Ipv4(10, 0, 0, 0),
      broadcast: cidr.Ipv4(10, 0, 0, 255),
      first_host: cidr.Ipv4(10, 0, 0, 1),
      last_host: cidr.Ipv4(10, 0, 0, 254),
      usable_hosts: 254,
      prefix: 24,
      hex_netmask: "0xFFFFFF00",
    ),
  )
}

// ------------------------------------------------------------------
// address parsing
// ------------------------------------------------------------------

pub fn ipaddress_from_string_1_test() {
  let a = "10.0.0.0"
  use address <- result.try(cidr.ip_address_from_string(a))
  let a2 = cidr.ip_address_to_string(address)
  should.equal(a, a2) |> Ok
}

pub fn ipaddress_from_string_2_test() {
  let a = "10.0.0.256"
  should.be_error(cidr.ip_address_from_string(a))
}

pub fn ipaddress_from_string_3_test() {
  let a = "10.0.0"
  should.be_error(cidr.ip_address_from_string(a))
}

pub fn ipaddress_from_string_4_test() {
  let a = "256.0.0.0"
  should.be_error(cidr.ip_address_from_string(a))
}

// ------------------------------------------------------------------
// subnet parsing
// ------------------------------------------------------------------

pub fn subnet_from_string_1_test() {
  let s = "10.0.0.0/24"
  use subnet <- result.try(cidr.subnet_from_string(s))
  let s2 = cidr.subnet_to_string(subnet)
  should.equal(s, s2) |> Ok
}

/// no smart collapsing is done
pub fn subnet_from_string_2_test() {
  let s = "AAAA:CCCC::::::/64"
  use subnet <- result.try(cidr.subnet_from_string(s))
  let s2 = cidr.subnet_to_string(subnet)
  should.not_equal(s, s2) |> Ok
}

pub fn subnet_from_string_2a_test() {
  let s = "AAAA:CCCC:0:0:0:0:0:0/64"
  use subnet <- result.try(cidr.subnet_from_string(s))
  let s2 = cidr.subnet_to_string(subnet)
  should.equal(s, s2) |> Ok
}

pub fn subnet_from_string_3_test() {
  let s = "i:am:a:cat!!"
  should.be_error(cidr.subnet_from_string(s))
}

pub fn valid_ipv4_subnet_test() {
  validate_subnet("192.168.1.1/32", Ipv4(192, 168, 1, 1), NetworkMask(32))
  validate_subnet("10.0.0.0/24", Ipv4(10, 0, 0, 0), NetworkMask(24))
}

pub fn invalid_ipv4_subnet_test() {
  should.be_error(cidr.subnet_from_string("10.0.0.0/-1"))
  should.be_error(cidr.subnet_from_string("10.0.0.0/33"))
  should.be_error(cidr.subnet_from_string("alpha.0.0.0/33"))
  should.be_error(cidr.subnet_from_string(".0.0.0/32"))
  should.be_error(cidr.subnet_from_string("10.0.0.0/-32"))
}

pub fn valid_ipv6_subnet_test() {
  validate_subnet(
    "0:0:0:0:0:0:0:0/128",
    Ipv6(0, 0, 0, 0, 0, 0, 0, 0),
    NetworkMask(128),
  )
  validate_subnet(
    "1:2:3:4:5:6:7:8/128",
    Ipv6(1, 2, 3, 4, 5, 6, 7, 8),
    NetworkMask(128),
  )
  validate_subnet(
    "1:2:3:4:0:0:0:0/64",
    Ipv6(1, 2, 3, 4, 0, 0, 0, 0),
    NetworkMask(64),
  )
  validate_subnet(
    "1A:2B:3C:4D:0:0:0:0/64",
    Ipv6(26, 43, 60, 77, 0, 0, 0, 0),
    NetworkMask(64),
  )
}

pub fn validate_subnet(
  s: String,
  address: cidr.IpAddress,
  mask: cidr.NetworkMask,
) -> Nil {
  let subnet = should.be_ok(cidr.subnet_from_string(s))
  should.equal(s, subnet |> cidr.subnet_to_string)
  should.equal(subnet, Subnet(address, mask))
}

pub fn invalid_ipv6_subnet_test() {
  should.be_error(cidr.subnet_from_string("i am a cat"))
  should.be_error(cidr.subnet_from_string("i:am:a:cat:with/9 lives"))
  should.be_error(cidr.subnet_from_string("2B:3C:4D:DD:FF:A1:11/64"))
  should.be_error(cidr.subnet_from_string("XX:2B:3C:4D:DD:FF:A1:11/64"))
}

// ------------------------------------------------------------------
// relationships
// ------------------------------------------------------------------

pub fn ipv4_inside_subnet_relationship_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/24"))
  let address = should.be_ok(cidr.ip_address_from_string("10.0.0.66"))
  should.equal(
    should.be_ok(cidr.relationship(subnet, address)),
    cidr.AddressIsInsideSubnet,
  )
}

pub fn ipv4_inside_subnet_relationship_2_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/24"))
  let address = should.be_ok(cidr.ip_address_from_string("10.0.0.0"))
  should.equal(
    should.be_ok(cidr.relationship(subnet, address)),
    cidr.AddressIsInsideSubnet,
  )
}

pub fn ipv4_inside_subnet_relationship_3_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/24"))
  let address = should.be_ok(cidr.ip_address_from_string("10.0.0.0"))
  should.equal(
    should.be_ok(cidr.relationship(subnet, address)),
    cidr.AddressIsInsideSubnet,
  )
}

pub fn ipv4_inside_subnet_relationship_4_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.99/24"))
  let address = should.be_ok(cidr.ip_address_from_string("10.0.0.1"))
  should.equal(
    should.be_ok(cidr.relationship(subnet, address)),
    cidr.AddressIsInsideSubnet,
  )
}

pub fn ipv4_inside_subnet_relationship_5_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/24"))
  let address = should.be_ok(cidr.ip_address_from_string("10.0.0.254"))
  should.equal(
    should.be_ok(cidr.relationship(subnet, address)),
    cidr.AddressIsInsideSubnet,
  )
}

pub fn ipv4_inside_subnet_relationship_6_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/24"))
  let address = should.be_ok(cidr.ip_address_from_string("10.0.0.0"))
  should.equal(
    should.be_ok(cidr.relationship(subnet, address)),
    cidr.AddressIsInsideSubnet,
  )
}

pub fn ipv4_inside_subnet_relationship_7_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/24"))
  let address = should.be_ok(cidr.ip_address_from_string("10.0.0.255"))
  should.equal(
    should.be_ok(cidr.relationship(subnet, address)),
    cidr.AddressIsInsideSubnet,
  )
}

pub fn ipv4_outside_relationship_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/24"))
  let address = should.be_ok(cidr.ip_address_from_string("10.0.2.1"))
  should.equal(
    should.be_ok(cidr.relationship(subnet, address)),
    cidr.AddressIsOutsideSubnet,
  )
}

pub fn ipv4_unrelated_relationship_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/24"))
  let address = should.be_ok(cidr.ip_address_from_string(":::::::1"))
  should.be_error(cidr.relationship(subnet, address))
}

pub fn ipv6_inside_subnet_relationship_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("AAAA:::::::/64"))
  let address = should.be_ok(cidr.ip_address_from_string("AAAA:::::::CCCC"))
  should.equal(
    should.be_ok(cidr.relationship(subnet, address)),
    cidr.AddressIsInsideSubnet,
  )
}

pub fn ipv6_outside_relationship_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("AAAA:CCCC::::::/64"))
  let address = should.be_ok(cidr.ip_address_from_string("AAAA:DDDD::::::BBBB"))
  should.equal(
    should.be_ok(cidr.relationship(subnet, address)),
    cidr.AddressIsOutsideSubnet,
  )
}

pub fn ipv6_unrelated_relationship_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("AAAA:CCCC::::::/64"))
  let address = should.be_ok(cidr.ip_address_from_string("192.168.1.1"))
  should.be_error(cidr.relationship(subnet, address))
}

// ------------------------------------------------------------------
// rendering
// ------------------------------------------------------------------

pub fn ipv4_string_test() {
  let ipv4_address = Ipv4(10, 0, 0, 1)
  let ipv4_str = cidr.ip_address_to_string(ipv4_address)
  should.equal(ipv4_str, "10.0.0.1")
}

pub fn ipv6_string_test() {
  let ipv6_address = Ipv6(0, 0, 0, 0, 0, 0, 0, 1)
  let ipv6_str = cidr.ip_address_to_string(ipv6_address)
  should.equal(ipv6_str, "0:0:0:0:0:0:0:1")
}

// ------------------------------------------------------------------
// metadata
// ------------------------------------------------------------------

pub fn ipv4_metadata_1_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/24"))
  let network = should.be_ok(cidr.ip_address_from_string("10.0.0.0"))
  let broadcast = should.be_ok(cidr.ip_address_from_string("10.0.0.255"))
  let first_host = should.be_ok(cidr.ip_address_from_string("10.0.0.1"))
  let last_host = should.be_ok(cidr.ip_address_from_string("10.0.0.254"))
  let usable_hosts = 254
  let prefix = 24
  let hex_netmask = "0xFFFFFF00"
  should.equal(
    should.be_ok(cidr.metadata(subnet)),
    cidr.SubnetMetadata(
      network:,
      broadcast:,
      first_host:,
      last_host:,
      usable_hosts:,
      prefix:,
      hex_netmask:,
    ),
  )
}

pub fn ipv4_metadata_2_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/24"))
  let network = should.be_ok(cidr.ip_address_from_string("10.0.0.0"))
  let broadcast = should.be_ok(cidr.ip_address_from_string("10.0.0.255"))
  let first_host = should.be_ok(cidr.ip_address_from_string("10.0.0.1"))
  let last_host = should.be_ok(cidr.ip_address_from_string("10.0.0.254"))
  let usable_hosts = 254
  let prefix = 24
  let hex_netmask = "0xFFFFFF00"
  should.equal(
    cidr.metadata(subnet),
    cidr.SubnetMetadata(
      network:,
      broadcast:,
      first_host:,
      last_host:,
      usable_hosts:,
      prefix:,
      hex_netmask:,
    )
      |> Ok,
  )
}

pub fn ipv4_metadata_3_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/25"))
  let network = should.be_ok(cidr.ip_address_from_string("10.0.0.0"))
  let broadcast = should.be_ok(cidr.ip_address_from_string("10.0.0.127"))
  let first_host = should.be_ok(cidr.ip_address_from_string("10.0.0.1"))
  let last_host = should.be_ok(cidr.ip_address_from_string("10.0.0.126"))
  let usable_hosts = 126
  let prefix = 25
  let hex_netmask = "0xFFFFFF80"
  should.equal(
    cidr.metadata(subnet),
    cidr.SubnetMetadata(
      network:,
      broadcast:,
      first_host:,
      last_host:,
      usable_hosts:,
      prefix:,
      hex_netmask:,
    )
      |> Ok,
  )
}

pub fn ipv4_metadata_4_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/26"))
  let network = should.be_ok(cidr.ip_address_from_string("10.0.0.0"))
  let broadcast = should.be_ok(cidr.ip_address_from_string("10.0.0.63"))
  let first_host = should.be_ok(cidr.ip_address_from_string("10.0.0.1"))
  let last_host = should.be_ok(cidr.ip_address_from_string("10.0.0.62"))
  let usable_hosts = 62
  let prefix = 26
  let hex_netmask = "0xFFFFFFC0"
  should.equal(
    cidr.metadata(subnet),
    cidr.SubnetMetadata(
      network:,
      broadcast:,
      first_host:,
      last_host:,
      usable_hosts:,
      prefix:,
      hex_netmask:,
    )
      |> Ok,
  )
}

pub fn ipv4_metadata_5_test() {
  // note this subnet starts at .64 and not at .0
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.64/26"))
  let network = should.be_ok(cidr.ip_address_from_string("10.0.0.64"))
  let broadcast = should.be_ok(cidr.ip_address_from_string("10.0.0.127"))
  let first_host = should.be_ok(cidr.ip_address_from_string("10.0.0.65"))
  let last_host = should.be_ok(cidr.ip_address_from_string("10.0.0.126"))
  let usable_hosts = 62
  let prefix = 26
  let hex_netmask = "0xFFFFFFC0"
  should.equal(
    cidr.metadata(subnet),
    cidr.SubnetMetadata(
      network:,
      broadcast:,
      first_host:,
      last_host:,
      usable_hosts:,
      prefix:,
      hex_netmask:,
    )
      |> Ok,
  )
}

pub fn ipv4_metadata_slash23_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/23"))
  let m = should.be_ok(cidr.metadata(subnet))
  should.equal(m.network, Ipv4(10, 0, 0, 0))
  should.equal(m.broadcast, Ipv4(10, 0, 1, 255))
  should.equal(m.first_host, Ipv4(10, 0, 0, 1))
  should.equal(m.last_host, Ipv4(10, 0, 1, 254))
  should.equal(m.usable_hosts, 510)
  should.equal(m.hex_netmask, "0xFFFFFE00")
}

pub fn ipv6_metadata_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("1:2:3:4:0:0:0:0/64"))
  let m = should.be_ok(cidr.metadata(subnet))
  should.equal(m.network, Ipv6(1, 2, 3, 4, 0, 0, 0, 0))
  // the host part is the last 64 bits, i.e. components 5..8
  should.equal(m.broadcast, Ipv6(1, 2, 3, 4, 65_535, 65_535, 65_535, 65_535))
  should.equal(m.first_host, Ipv6(1, 2, 3, 4, 0, 0, 0, 1))
  should.equal(m.last_host, Ipv6(1, 2, 3, 4, 65_535, 65_535, 65_535, 65_534))
  // 2**64 - 2, exact
  should.equal(m.usable_hosts, 18_446_744_073_709_551_614)
  should.equal(m.prefix, 64)
  should.equal(
    m.hex_netmask,
    "0x" <> string.repeat("F", 16) <> string.repeat("0", 16),
  )
}

pub fn ipv6_metadata_small_subnet_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("0:0:0:0:0:0:0:0/124"))
  let m = should.be_ok(cidr.metadata(subnet))
  should.equal(m.first_host, Ipv6(0, 0, 0, 0, 0, 0, 0, 1))
  should.equal(m.last_host, Ipv6(0, 0, 0, 0, 0, 0, 0, 14))
  should.equal(m.usable_hosts, 14)
  // a /124 ipv6 mask is 128 bits wide: 31 hex F's then 0
  should.equal(m.hex_netmask, "0x" <> string.repeat("F", 31) <> "0")
}

// ------------------------------------------------------------------
// next / next_usable
// ------------------------------------------------------------------

pub fn ipv4_next_1_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/24"))
  let current = should.be_ok(cidr.ip_address_from_string("10.0.0.1"))
  let next = should.be_ok(cidr.ip_address_from_string("10.0.0.2"))
  should.equal(should.be_ok(cidr.next(subnet, current)), next)
}

pub fn ipv4_next_2_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/24"))
  let current = should.be_ok(cidr.ip_address_from_string("10.0.0.253"))
  let next = should.be_ok(cidr.ip_address_from_string("10.0.0.254"))
  should.equal(should.be_ok(cidr.next(subnet, current)), next)
}

pub fn ipv4_next_3_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/24"))
  let current = should.be_ok(cidr.ip_address_from_string("10.0.0.254"))
  let next = should.be_ok(cidr.ip_address_from_string("10.0.0.255"))
  should.equal(should.be_ok(cidr.next(subnet, current)), next)
}

pub fn ipv4_next_usable_1_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/24"))
  let current = should.be_ok(cidr.ip_address_from_string("10.0.0.0"))
  let next = should.be_ok(cidr.ip_address_from_string("10.0.0.1"))
  should.equal(should.be_ok(cidr.next_usable(subnet, current)), next)
}

pub fn ipv4_next_usable_2_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/24"))
  let current = should.be_ok(cidr.ip_address_from_string("10.0.0.252"))
  let next = should.be_ok(cidr.ip_address_from_string("10.0.0.253"))
  should.equal(should.be_ok(cidr.next_usable(subnet, current)), next)
}

pub fn ipv4_next_usable_3_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/24"))
  let current = should.be_ok(cidr.ip_address_from_string("10.0.0.253"))
  let next = should.be_ok(cidr.ip_address_from_string("10.0.0.254"))
  should.equal(should.be_ok(cidr.next_usable(subnet, current)), next)
}

pub fn ipv4_next_usable_4_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/24"))
  let current = should.be_ok(cidr.ip_address_from_string("10.0.0.254"))
  should.be_error(cidr.next_usable(subnet, current))
}

/// component rollover at the max_value boundary: the last octet
/// wraps and the carry propagates into the next-higher octet
pub fn ipv4_next_rollover_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/23"))
  should.equal(
    should.be_ok(cidr.next(subnet, Ipv4(10, 0, 0, 255))),
    Ipv4(10, 0, 1, 0),
  )
}

pub fn ipv4_next_rollover_usable_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/23"))
  should.equal(
    should.be_ok(cidr.next_usable(subnet, Ipv4(10, 0, 0, 254))),
    Ipv4(10, 0, 0, 255),
  )
}

pub fn ipv4_next_exhausted_test() {
  // last host of the subnet: no next address exists
  let subnet = should.be_ok(cidr.subnet_from_string("10.0.0.0/24"))
  should.be_error(cidr.next(subnet, Ipv4(10, 0, 0, 255)))
  should.be_error(cidr.next_usable(subnet, Ipv4(10, 0, 0, 254)))
}

pub fn ipv6_next_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("0:0:0:0:0:0:0:0/120"))
  should.equal(
    should.be_ok(cidr.next(subnet, Ipv6(0, 0, 0, 0, 0, 0, 0, 0))),
    Ipv6(0, 0, 0, 0, 0, 0, 0, 1),
  )
  should.equal(
    should.be_ok(cidr.next(subnet, Ipv6(0, 0, 0, 0, 0, 0, 0, 1))),
    Ipv6(0, 0, 0, 0, 0, 0, 0, 2),
  )
}

pub fn ipv6_next_rollover_test() {
  // /96: host bits span the last two components, so a carry from
  // component 8 into component 7 remains inside the subnet
  let subnet = should.be_ok(cidr.subnet_from_string("0:0:0:0:0:0:0:0/96"))
  should.equal(
    should.be_ok(cidr.next(subnet, Ipv6(0, 0, 0, 0, 0, 0, 0, 255))),
    Ipv6(0, 0, 0, 0, 0, 0, 0, 256),
  )
  // carry propagates into the next-higher component
  should.equal(
    should.be_ok(cidr.next(subnet, Ipv6(0, 0, 0, 0, 0, 0, 0, 65_535))),
    Ipv6(0, 0, 0, 0, 0, 0, 1, 0),
  )
}

pub fn ipv6_next_exhausted_test() {
  // ::65535 is the last address of a /112; the next address
  // crosses the network boundary and must be refused
  let subnet = should.be_ok(cidr.subnet_from_string("0:0:0:0:0:0:0:0/112"))
  should.be_error(cidr.next(subnet, Ipv6(0, 0, 0, 0, 0, 0, 0, 65_535)))
}

// ------------------------------------------------------------------
// netmask_from_string
// ------------------------------------------------------------------

pub fn netmask_from_dotted_quad_test() {
  should.equal(cidr.netmask_from_string("255.255.255.0"), Ok(NetworkMask(24)))
  should.equal(cidr.netmask_from_string("255.255.0.0"), Ok(NetworkMask(16)))
  should.equal(cidr.netmask_from_string("255.255.254.0"), Ok(NetworkMask(23)))
  should.equal(cidr.netmask_from_string("255.128.0.0"), Ok(NetworkMask(9)))
  should.equal(cidr.netmask_from_string("255.0.0.0"), Ok(NetworkMask(8)))
  should.equal(cidr.netmask_from_string("128.0.0.0"), Ok(NetworkMask(1)))
  should.equal(cidr.netmask_from_string("255.255.255.255"), Ok(NetworkMask(32)))
}

pub fn netmask_from_dotted_quad_trims_whitespace_test() {
  should.equal(
    cidr.netmask_from_string("  255.255.255.0  "),
    Ok(NetworkMask(24)),
  )
}

pub fn netmask_from_hex_test() {
  should.equal(cidr.netmask_from_string("0xffffff00"), Ok(NetworkMask(24)))
  should.equal(cidr.netmask_from_string("0xffff0000"), Ok(NetworkMask(16)))
  should.equal(cidr.netmask_from_string("0Xffffff00"), Ok(NetworkMask(24)))
  should.equal(cidr.netmask_from_string("0xff000000"), Ok(NetworkMask(8)))
}

pub fn netmask_from_cidr_test() {
  should.equal(cidr.netmask_from_string("/24"), Ok(NetworkMask(24)))
  should.equal(cidr.netmask_from_string("24"), Ok(NetworkMask(24)))
  should.equal(cidr.netmask_from_string("/16"), Ok(NetworkMask(16)))
  should.equal(cidr.netmask_from_string("/128"), Ok(NetworkMask(128)))
}

pub fn netmask_invalid_test() {
  // empty and garbage
  should.equal(
    cidr.netmask_from_string(""),
    Error(cidr.InvalidNetmaskParseError("")),
  )
  should.be_error(cidr.netmask_from_string("0xzz"))
  should.be_error(cidr.netmask_from_string("cat"))
  should.be_error(cidr.netmask_from_string("1.2.3"))
  // hex out of 32-bit range
  should.be_error(cidr.netmask_from_string("0x1ffffffff"))
  // not mask octets: 1 and 10 are not prefix lengths
  should.be_error(cidr.netmask_from_string("10.0.0.1"))
  should.be_error(cidr.netmask_from_string("0.0.0.1"))
  // octet out of range
  should.be_error(cidr.netmask_from_string("256.0.0.0"))
}

/// dot/hex masks must be contiguous from the left
pub fn netmask_non_contiguous_test() {
  should.be_error(cidr.netmask_from_string("255.0.255.0"))
  should.be_error(cidr.netmask_from_string("255.254.252.0"))
  should.be_error(cidr.netmask_from_string("255.255.0.255"))
  should.be_error(cidr.netmask_from_string("128.128.0.0"))
}

pub fn netmask_out_of_range_test() {
  should.equal(
    cidr.netmask_from_string("-1"),
    Error(cidr.MaskTooSmallParseError(-1)),
  )
  should.equal(
    cidr.netmask_from_string("/129"),
    Error(cidr.MaskTooLargeParseError(129)),
  )
  should.equal(
    cidr.netmask_from_string("129"),
    Error(cidr.MaskTooLargeParseError(129)),
  )
}

// ------------------------------------------------------------------
// netmask rendering
// ------------------------------------------------------------------

pub fn netmask_to_quad_dot_test() {
  should.equal(cidr.netmask_to_quad_dot(NetworkMask(24)), "255.255.255.0")
  should.equal(cidr.netmask_to_quad_dot(NetworkMask(23)), "255.255.254.0")
  should.equal(cidr.netmask_to_quad_dot(NetworkMask(9)), "255.128.0.0")
  should.equal(cidr.netmask_to_quad_dot(NetworkMask(8)), "255.0.0.0")
  should.equal(cidr.netmask_to_quad_dot(NetworkMask(1)), "128.0.0.0")
  should.equal(cidr.netmask_to_quad_dot(NetworkMask(32)), "255.255.255.255")
  should.equal(cidr.netmask_to_quad_dot(NetworkMask(0)), "0.0.0.0")
  // ipv6-sized counts render as 0.0.0.0; quad dot is an ipv4 form
  should.equal(cidr.netmask_to_quad_dot(NetworkMask(64)), "0.0.0.0")
}

pub fn netmask_to_cidr_test() {
  should.equal(cidr.netmask_to_cidr(NetworkMask(24)), "/24")
  should.equal(cidr.netmask_to_cidr(NetworkMask(16)), "/16")
  should.equal(cidr.netmask_to_cidr(NetworkMask(128)), "/128")
}

pub fn netmask_round_trip_test() {
  let assert Ok(mask) = cidr.netmask_from_string("255.255.255.0")
  should.equal(cidr.netmask_to_quad_dot(mask), "255.255.255.0")
  should.equal(cidr.netmask_to_cidr(mask), "/24")
  should.equal(cidr.netmask_to_string(mask), "0xFFFFFF00")

  let assert Ok(mask2) = cidr.netmask_from_string("0xfffffe00")
  should.equal(cidr.netmask_to_quad_dot(mask2), "255.255.254.0")
  should.equal(cidr.netmask_to_cidr(mask2), "/23")
}

// ------------------------------------------------------------------
// zero-length masks (/0)
// ------------------------------------------------------------------

/// the regression: the "anywhere" route from gateway configs
pub fn subnet_from_string_zero_mask_test() {
  should.equal(
    cidr.subnet_from_string("0.0.0.0/0"),
    Ok(Subnet(Ipv4(0, 0, 0, 0), NetworkMask(0))),
  )
  validate_subnet("0.0.0.0/0", Ipv4(0, 0, 0, 0), NetworkMask(0))
  validate_subnet("10.0.0.0/0", Ipv4(10, 0, 0, 0), NetworkMask(0))
  validate_subnet(
    "0:0:0:0:0:0:0:0/0",
    Ipv6(0, 0, 0, 0, 0, 0, 0, 0),
    NetworkMask(0),
  )
}

pub fn netmask_from_cidr_zero_test() {
  should.equal(cidr.netmask_from_string("/0"), Ok(NetworkMask(0)))
  should.equal(cidr.netmask_from_string("0"), Ok(NetworkMask(0)))
}

/// zero mask in the other notations must agree with /0
/// (requires the octets_to_netmask `c < 1` -> `c < 0` change)
pub fn netmask_from_zero_notations_test() {
  should.equal(cidr.netmask_from_string("0.0.0.0"), Ok(NetworkMask(0)))
  should.equal(cidr.netmask_from_string("0x00000000"), Ok(NetworkMask(0)))
}

pub fn ipv4_metadata_slash0_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("0.0.0.0/0"))
  let m = should.be_ok(cidr.metadata(subnet))
  should.equal(m.network, Ipv4(0, 0, 0, 0))
  should.equal(m.broadcast, Ipv4(255, 255, 255, 255))
  should.equal(m.first_host, Ipv4(0, 0, 0, 1))
  should.equal(m.last_host, Ipv4(255, 255, 255, 254))
  // 2**32 - 2, exact
  should.equal(m.usable_hosts, 4_294_967_294)
  should.equal(m.prefix, 0)
  should.equal(m.hex_netmask, "0x00000000")
}

pub fn ipv4_slash0_relationships_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("0.0.0.0/0"))
  // a /0 contains every ipv4 address
  should.equal(
    should.be_ok(cidr.relationship(subnet, Ipv4(0, 0, 0, 0))),
    cidr.AddressIsInsideSubnet,
  )
  should.equal(
    should.be_ok(cidr.relationship(subnet, Ipv4(10, 1, 2, 3))),
    cidr.AddressIsInsideSubnet,
  )
  should.equal(
    should.be_ok(cidr.relationship(subnet, Ipv4(255, 255, 255, 255))),
    cidr.AddressIsInsideSubnet,
  )
}

pub fn ipv4_next_slash0_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("0.0.0.0/0"))
  should.equal(
    should.be_ok(cidr.next(subnet, Ipv4(0, 0, 0, 0))),
    Ipv4(0, 0, 0, 1),
  )
  should.equal(
    should.be_ok(cidr.next_usable(subnet, Ipv4(0, 0, 0, 0))),
    Ipv4(0, 0, 0, 1),
  )
  should.equal(
    should.be_ok(cidr.next(subnet, Ipv4(10, 0, 0, 255))),
    Ipv4(10, 0, 1, 0),
  )
}

pub fn ipv6_slash0_test() {
  let subnet = should.be_ok(cidr.subnet_from_string("0:0:0:0:0:0:0:0/0"))
  let m = should.be_ok(cidr.metadata(subnet))
  should.equal(m.network, Ipv6(0, 0, 0, 0, 0, 0, 0, 0))
  should.equal(
    m.broadcast,
    Ipv6(65_535, 65_535, 65_535, 65_535, 65_535, 65_535, 65_535, 65_535),
  )
  should.equal(m.first_host, Ipv6(0, 0, 0, 0, 0, 0, 0, 1))
  should.equal(
    m.last_host,
    Ipv6(65_535, 65_535, 65_535, 65_535, 65_535, 65_535, 65_535, 65_534),
  )
  // 2**128 - 2, exact
  should.equal(
    m.usable_hosts,
    340_282_366_920_938_463_463_374_607_431_768_211_454,
  )
  should.equal(m.prefix, 0)
  // prefix 0 renders through the 32-bit branch, like any prefix <= 32
  should.equal(m.hex_netmask, "0x00000000")
}
