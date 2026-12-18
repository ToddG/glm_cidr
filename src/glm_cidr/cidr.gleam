import gleam/bit_array
import gleam/int
import gleam/list
import gleam/order
import gleam/result
import gleam/string

/// Parse a string with an internet address and network mask delimited
/// with a slash "/", return a subnet.
///
/// ## Examples
///
/// ```gleam
/// subnet_from_string("10.0.0.0/24")
/// >> Ok(Subnet(Ipv4(10, 0, 0, 0), NetworkMask(24)))
///
/// echo subnet(":::::::0/128")
/// >> Ok(Subnet(Ipv6(0, 0, 0, 0, 0, 0, 0, 0), NetworkMask(128)))
/// ```
///
pub fn subnet_from_string(s: String) -> Result(Subnet, ParseError) {
  case s |> string.split_once(on: network_and_mask_separator) {
    Error(_) -> Error(SplitAddressFromMaskParseError)
    Ok(#(a, b)) -> parse_address_and_mask_strings(a, b)
  }
}

/// Render a network subnet to a string.
///
/// ## Examples
///
/// ```gleam
/// use s1 <- result.try(subnet_from_string("10.0.0.0/24"))
/// s1 |> subnet_to_string
/// -> "10.0.0.0/24"
///
/// // Note that this library does not smart collapse zeros
/// // in Ipv6 addresses.
/// use s2 <- result.try(subnet(":::::::/128"))
/// ->"0:0:0:0:0:0:0:0/128"
/// ```
///
pub fn subnet_to_string(subnet: Subnet) -> String {
  ip_address_to_string(subnet.address)
  <> network_and_mask_separator
  <> subnet.netmask.count |> int.to_string
}

/// Render an IP Address to a string.
///
/// ## Examples
///
/// ```gleam
/// let a1 = cidr.Ipv4(10, 0, 0, 1)
/// a1 |> ip_address_to_string
/// -> "10.0.0.1"
///
/// // Note that this library does not smart collapse zeros
/// // in Ipv6 addresses.
/// let a2 = cidr.Ipv6(10, 0, 0, 0, 0, 0, 0, 1)
/// a2 |> ip_address_to_string
/// -> "a:0:0:0:0:0:0:1"
/// ```
///
pub fn ip_address_to_string(address: IpAddress) -> String {
  case address {
    Ipv6(a:, b:, c:, d:, e:, f:, g:, h:) -> {
      [a, b, c, d, e, f, g, h]
      |> list.map(int.to_base16)
      |> string.join(ipv6_component_separator)
    }
    Ipv4(a:, b:, c:, d:) -> {
      [a, b, c, d]
      |> list.map(int.to_string)
      |> string.join(ipv4_component_separator)
    }
  }
}

/// Render Netmask to a hex string, e.g. 0xffffff00
pub fn netmask_to_string(netmask: NetworkMask) -> String {
  netmask.count |> cidr_prefix_length_to_netmask
}

/// Render netmask as quad dot notation, e.g. 255.255.255.0
///
/// Only meaningful for ipv4 netmasks (count 0..32); an ipv6-sized
/// count renders as 0.0.0.0.
pub fn netmask_to_quad_dot(netmask: NetworkMask) -> String {
  // quad-dot is an ipv4 form; larger counts render as an empty mask
  case netmask.count > 32 {
    True -> "0.0.0.0"
    False ->
      [0, 1, 2, 3]
      |> list.map(fn(octet) { quad_dot_octet(netmask.count - octet * 8) })
      |> list.map(int.to_string)
      |> string.join(".")
  }
}

/// the value of one mask octet, given the number of mask bits
/// remaining for it: 24 -> 255, 23 -> 254, ..., 1 -> 128, <= 0 -> 0
fn quad_dot_octet(remaining_bits: Int) -> Int {
  case remaining_bits {
    bits if bits >= 8 -> 255
    7 -> 254
    6 -> 252
    5 -> 248
    4 -> 240
    3 -> 224
    2 -> 192
    1 -> 128
    _ -> 0
  }
}

/// Render netmask to cidr count, e.g. /16
pub fn netmask_to_cidr(netmask: NetworkMask) -> String {
  "/" <> int.to_string(netmask.count)
}

/// Parse a netmask from a string, where the string could be
/// formatted as one of:
///
/// * hex notation: 0xffffff00
/// * dot notation: 255.255.255.0
/// * cidr notation: /16
///
/// A bare integer, e.g. "16", is treated as cidr notation. Dot and
/// hex notation are 32-bit (ipv4) masks and must be contiguous from
/// the left, e.g. "255.0.255.0" is rejected.
pub fn netmask_from_string(input: String) -> Result(NetworkMask, ParseError) {
  let input = string.trim(input)
  case input {
    "" -> Error(InvalidNetmaskParseError(input))
    "/" <> digits -> cidr_notation_to_netmask(digits, input)
    "0x" <> hex -> hex_netmask_to_netmask(hex, input)
    "0X" <> hex -> hex_netmask_to_netmask(hex, input)
    _ ->
      case string.split(input, ".") {
        [a, b, c, d] -> dotted_quad_to_netmask([a, b, c, d], input)
        _ -> cidr_notation_to_netmask(input, input)
      }
  }
}

/// "/16" (or bare "16"); the family is unknowable from digits alone,
/// so accept 0..128 per the NetworkMask docs
fn cidr_notation_to_netmask(
  digits: String,
  original: String,
) -> Result(NetworkMask, ParseError) {
  digits
  |> int.parse
  |> result.map_error(fn(_) { InvalidNetmaskParseError(original) })
  |> result.try(fn(count) {
    case count {
      c if c > 128 -> Error(MaskTooLargeParseError(count))
      c if c < 0 -> Error(MaskTooSmallParseError(count))
      c -> Ok(NetworkMask(c))
    }
  })
}

fn dotted_quad_to_netmask(
  parts: List(String),
  original: String,
) -> Result(NetworkMask, ParseError) {
  use octets <- result.try(
    parts
    |> list.try_map(fn(part) {
      part
      |> int.parse
      |> result.try(fn(octet) {
        case octet >= 0 && octet <= 255 {
          True -> Ok(octet)
          False -> Error(Nil)
        }
      })
    })
    |> result.map_error(fn(_) { InvalidNetmaskParseError(original) }),
  )
  octets_to_netmask(octets, original)
}

fn hex_netmask_to_netmask(
  hex: String,
  original: String,
) -> Result(NetworkMask, ParseError) {
  use value <- result.try(
    hex
    |> int.base_parse(16)
    |> result.map_error(fn(_) { InvalidNetmaskParseError(original) }),
  )
  case value >= 0 && value <= 0xFFFF_FFFF {
    False -> Error(InvalidNetmaskParseError(original))
    True ->
      octets_to_netmask(
        [
          value / 16_777_216 % 256,
          value / 65_536 % 256,
          value / 256 % 256,
          value % 256,
        ],
        original,
      )
  }
}

/// mask octets -> mask bit count, enforcing contiguity: full octets,
/// at most one partial octet, then only zero octets
fn octets_to_netmask(
  octets: List(Int),
  original: String,
) -> Result(NetworkMask, ParseError) {
  use count <- result.try(contiguous_mask_bit_count(octets, original))
  case count {
    c if c < 0 -> Error(MaskTooSmallParseError(c))
    c -> Ok(NetworkMask(c))
  }
}

fn contiguous_mask_bit_count(
  octets: List(Int),
  original: String,
) -> Result(Int, ParseError) {
  octets
  |> list.map(mask_octet_bits)
  |> count_contiguous_bits(True, 0)
  |> result.map_error(fn(_) { InvalidNetmaskParseError(original) })
}

/// only these nine values are valid mask octets; the Int is the
/// number of leading one bits
fn mask_octet_bits(octet: Int) -> Result(Int, Nil) {
  case octet {
    255 -> Ok(8)
    254 -> Ok(7)
    252 -> Ok(6)
    248 -> Ok(5)
    240 -> Ok(4)
    224 -> Ok(3)
    192 -> Ok(2)
    128 -> Ok(1)
    0 -> Ok(0)
    _ -> Error(Nil)
  }
}

/// full_octets_so_far=True means a partial octet hasn't been seen
/// yet; once it has, every remaining octet must be 0
fn count_contiguous_bits(
  bits: List(Result(Int, Nil)),
  full_octets_so_far: Bool,
  acc: Int,
) -> Result(Int, Nil) {
  case bits {
    [] -> Ok(acc)
    [Ok(b), ..rest] ->
      case b, full_octets_so_far {
        8, True -> count_contiguous_bits(rest, True, acc + 8)
        0, _ -> count_contiguous_bits(rest, False, acc)
        _, True -> count_contiguous_bits(rest, False, acc + b)
        _, False -> Error(Nil)
      }
    [Error(_), ..] -> Error(Nil)
  }
}

/// Parse an ip address from a string.
///
/// ## Examples
///
/// ```gleam
/// use a1 <- result.try(cidr.ip_address_from_string("10.0.0.1"))
/// a1
/// |> string.inspect
/// -> Ipv4(10, 0, 0, 1)
///
/// use a2 <- result.try(cidr.ip_address_from_string(":::::::1"))
/// a2
/// |> string.inspect
/// -> Ipv6(0, 0, 0, 0, 0, 0, 0, 1)
/// ```
pub fn ip_address_from_string(
  address: String,
) -> Result(IpAddress, ParseError) {
  result.try_recover(parse_ipv4_address_string(address), fn(ipv4_parse_error) {
    case parse_ipv6_address_string(address) {
      Ok(subnet) -> Ok(subnet)
      Error(ipv6_parse_error) ->
        Error(ParseErrors([ipv4_parse_error, ipv6_parse_error]))
    }
  })
}

/// Return the next address in the subnet, after the given address. Returns an
/// error if the given address is not in the subnet, or if there are no more
/// addresses left in the subnet. Returns the full set of addresses, after
/// the passed in address.
///
/// ## Examples:
///
/// ```gleam
/// let s1 =
///   Subnet(address: Ipv4(10, 0, 0, 0), netmask: NetworkMask(24))
/// let a1 = Ipv4(10, 0, 0, 0)
/// next(s1, a1)
/// -> Ipv4(10, 0, 0, 1)
///
/// let a2 = Ipv4(10, 0, 0, 254)
/// next(s1, a2)
/// -> Ipv4(10, 0, 0, 255)
/// ```
///
pub fn next(
  subnet: Subnet,
  address: IpAddress,
) -> Result(IpAddress, CidrError) {
  case relationship(subnet, address) {
    Error(e) -> Error(e)
    Ok(r) ->
      case r {
        AddressIsInsideSubnet -> {
          use next_address <- result.try(increment_ip_address(address))
          case relationship(subnet, next_address) {
            Error(e) -> Error(e)
            Ok(r) ->
              case r {
                AddressIsInsideSubnet -> next_address |> Ok
                t ->
                  Error(UnableToFindNextAddress(
                    subnet,
                    next_address,
                    t,
                    "calculated next address is invalid",
                  ))
              }
          }
        }
        t ->
          Error(UnableToFindNextAddress(
            subnet,
            address,
            t,
            "passed in address is invalid",
          ))
      }
  }
}

/// Return the next usable address. Differs from `usable()` in
/// that it omits the .255 (broadcast) address for a
/// 10.0.0.0/24 network segment.
///
/// ## Examples
///
/// ```gleam
/// let s1 =
///   Subnet(address: Ipv4(10, 0, 0, 0), netmask: NetworkMask(24))
/// let a1 = Ipv4(10, 0, 0, 0)
/// next_usable(s1, a1)
/// -> Ipv4(10, 0, 0, 1)
///
/// let a2 = Ipv4(10, 0, 0, 254)
/// next_usable(s1, a2)
/// -> Error(AddressIsOutsideUsableRange(Ipv4(10, 0, 0, 255), Subnet(Ipv4(10, 0, 0, 0), NetworkMask(24)), Gt))
/// ```
///
pub fn next_usable(
  subnet: Subnet,
  address: IpAddress,
) -> Result(IpAddress, CidrError) {
  use subnet_metadata <- result.try(metadata(subnet))
  use next_address <- result.try(next(subnet, address))

  case
    compare_ip_address_addresses(
      next_address,
      subnet_metadata.last_host,
      subnet.netmask.count,
    )
  {
    Ok(comparison_result) -> {
      case comparison_result {
        order.Lt | order.Eq -> {
          next_address |> Ok
        }
        t -> Error(AddressIsOutsideUsableRange(next_address, subnet, t))
      }
    }
    Error(e) -> Error(UnableToFindNextUsableAddress(address, subnet, e))
  }
}

/// Given a subnet and an internet address, determine the relationship between the two.
///
/// ## Examples
///
/// ```gleam
/// let s1 =
///   Subnet(address: Ipv4(10, 0, 0, 0), netmask: NetworkMask(24))
/// relationship(s1, Ipv4(10, 0, 0, 0))
/// -> Ok(AddressIsInsideSubnet)
/// relationship(s1, Ipv4(10, 0, 0, 255))
/// -> Ok(AddressIsInsideSubnet)
/// relationship(s1, Ipv4(11, 0, 0, 255))
/// -> Ok(AddressIsOutsideSubnet)
/// ```
pub fn relationship(
  subnet: Subnet,
  address: IpAddress,
) -> Result(AddressSubnetRelationship, CidrError) {
  case address, subnet.address {
    Ipv6(_, _, _, _, _, _, _, _), Ipv6(_, _, _, _, _, _, _, _) -> {
      calculate_relationship(subnet, address)
    }
    Ipv4(_, _, _, _), Ipv4(_, _, _, _) -> {
      calculate_relationship(subnet, address)
    }
    Ipv6(_, _, _, _, _, _, _, _), Ipv4(_, _, _, _) ->
      Error(UnrelatedNetworkTypesIpv6Ipv4(subnet, address))
    Ipv4(_, _, _, _), Ipv6(_, _, _, _, _, _, _, _) ->
      Error(UnrelatedNetworkTypesIpv4Ipv6(subnet, address))
  }
}

/// IP Address
pub type IpAddress {
  /// The IPV4 representation of an IP Address (4 8 bit integers)
  Ipv4(a: Int, b: Int, c: Int, d: Int)
  /// The IPV6 representation of an IP Address (8 16 bit integers)
  Ipv6(a: Int, b: Int, c: Int, d: Int, e: Int, f: Int, g: Int, h: Int)
}

/// The number of bits in a network mask.
pub type NetworkMask {
  /// For IPV4, valid values are from 0 to 32
  /// For IPV6, valid values are from 0 to 128
  NetworkMask(count: Int)
}

/// A subnet defines a network using an IP Address and a NetMask
pub type Subnet {
  /// An IPV4 Subnet has 32 bits for the network and host address
  /// An IPV6 Subnet has 128 bits for the network and host address
  Subnet(address: IpAddress, netmask: NetworkMask)
}

/// # SubnetMetadata
///
/// SubnetMetadata about the usable addresses. By usable addresses, we mean the addresses that
/// are not already allocated by the networking system, e.g. the network address and the broadcast address.
///
/// ## Special cases:
///
/// Note that for both IPV4 and IPV6, this function follows the following convention:
///
///   IPV4 /32 -> single host                       -> 1 address
///   IPV4 /31 -> point-to-point link               -> 2 addresses
///   IPV4 /30 -> traditional point-to-point link   -> 2 addresses
///
///
/// ### Single Host Route (/32 | /128)
///
/// If the entire range is masked off, e.g. /32 or /128, then this is deemed to be a single host with no subnet,
/// and the function returns one usable address for both the first and last addresses.
///
/// ### Point-To-Point Links (/31 /127)
///
/// With all but one bit masked off, e.g. /32 or /127, then 2 hosts are returned. This is commonly used for the creation
/// of a point-to-point network with two usable addresses.
///
/// ### Traditional Point-To-Point Links (/30 /126)
///
/// With all but two bits masked off, e.g. /30 or /126, this defines a traditional point-to-point link. The first
/// and last addresses are allocated as network and broadcast addresses. This method returns the two remaining addresses
/// as first and last.
///
/// ### Standard Subnet (/29 /64)
///
/// With three or more bits available (IPV4) or 64 bits (IPV6), the first and last addresses are
/// and last addresses are allocated as network and broadcast addresses. This method returns the two remaining addresses
/// as first and last. The count for IPV4 returns the count of usable addresses, .e.g 2**(32-3) for a /29 IPV4 network and
/// 2**(128-64) for a /64 IPV4 network.
///
/// ## Summary
///
/// To keep things consistent, the behaviour of these special cases follows the same convention for both IPV4 and
/// IPV6. Even though IPV6 does not have a broadcast address, we are treating it as if it did.
///
pub type SubnetMetadata {
  SubnetMetadata(
    /// network address
    network: IpAddress,
    /// broadcast address
    broadcast: IpAddress,
    /// The first usable host address in the subnet. The first host is often
    /// the `gateway` or `default router` address, with hosts using the
    /// subsequent addresses up to and including the last usable host.
    first_host: IpAddress,
    /// The last usable host address in the subnet.
    last_host: IpAddress,
    /// The count of the usable host addresses in the subnet.
    usable_hosts: Int,
    /// The subnet network prefix as an int, e.g. /24.
    prefix: Int,
    /// The subnet network prefix as a hex string, e.g. 0xFFFFFF00
    hex_netmask: String,
  )
}

/// Parse errors are any error encontered while trying to parse user input into a subnet.
pub type ParseError {
  /// Unknown (default) Parse Error when we don't know what happened
  UnknownParseError
  /// Parse failed and fallback(s) also failed
  ParseErrors(errors: List(ParseError))
  /// Failed to split the address from the mask, probably missing the "/" separator
  SplitAddressFromMaskParseError
  /// The net mask is probably not parsing to an integer
  MaskParseError(Nil)
  /// The net mask can be <= 128 for ipv6, and <= 32 for  ipv4
  MaskTooLargeParseError(value: Int)
  /// The mask must be >= 0
  MaskTooSmallParseError(value: Int)
  /// The string is not a valid netmask, e.g. "255.0.255.0", "0xzz", ""
  InvalidNetmaskParseError(value: String)
  /// After splitting the address on ":" for ipv6 or "." for ipv4, there are too many strings
  AddressTooManyComponentsParseError(count: Int)
  /// After splitting the address on ":" for ipv6 or "." for ipv4, there are too few strings
  AddressTooFewComponentsParseError(count: Int)
  /// Parsing the hex string failed, max length 4 characters
  AddressComponentStringToIntParseError(s: String)
  /// Addresses must be between 0 and 2**16 for ipv6 or 0 and 2**8 for ipv4
  AddressComponentValueTooLargeParseError(value: Int)
}

pub type CidrError {
  SubnetSliceError(subnet: Subnet, bitarray: BitArray, bitarray_length: Int)
  UnrelatedNetworkTypesIpv6Ipv4(Subnet, IpAddress)
  UnrelatedNetworkTypesIpv4Ipv6(Subnet, IpAddress)
  IncrementIpAddressError
  MalformedBitArray
  NetworkSizeParseError(Nil)
  UnableToFindNextAddress(Subnet, IpAddress, AddressSubnetRelationship, String)
  AddressSliceError(address: BitArray, count: Int)
  AddressIsOutsideUsableRange(IpAddress, Subnet, order.Order)
  UnableToFindNextUsableAddress(IpAddress, Subnet, CidrError)
}

/// The relationship between an IP Address, and an Subnet
pub type AddressSubnetRelationship {
  /// The IP Address lies inside the Subnet
  AddressIsInsideSubnet
  /// The IP Address lies outside the Subnet
  AddressIsOutsideSubnet
}

/// IPV6 num_bits (128)
const ipv6_num_bits = 128

/// IPV6 address components are 16 bit (2**16)
const ipv6_address_component_max_size = 65_536

/// IPV6 address has 8 components
const ipv6_num_components = 8

/// IPV6 address component separator
const ipv6_component_separator = ":"

/// IPV6 number of characters in a component
const ipv6_num_component_characters = 4

/// IPV4 num_bits (32)
const ipv4_num_bits = 32

/// IPV4 address components are 8 bit (2**8)
const ipv4_address_component_max_size = 256

/// IPV4 address has 4 components
const ipv4_num_components = 4

/// IPV4 address component separator
const ipv4_component_separator = "."

/// IPV4 number of characters in a component
const ipv4_num_component_characters = 2

const network_and_mask_separator = "/"

// ==================================================================
// PRIVATE FUNCTIONS
// ==================================================================

fn calculate_relationship(
  subnet: Subnet,
  target_address: IpAddress,
) -> Result(AddressSubnetRelationship, CidrError) {
  compare_ip_address_networks(
    subnet.address,
    target_address,
    subnet.netmask.count,
  )
  |> result.try(fn(networks_compare) {
    case networks_compare {
      order.Lt -> Ok(AddressIsOutsideSubnet)
      order.Gt -> Ok(AddressIsOutsideSubnet)
      order.Eq -> Ok(AddressIsInsideSubnet)
    }
  })
}

fn compare_ip_address_networks(
  a: IpAddress,
  b: IpAddress,
  bits: Int,
) -> Result(order.Order, CidrError) {
  use a_bit_array <- result.try(
    a |> ip_address_to_bit_array |> slice_network(bits),
  )
  use b_bit_array <- result.try(
    b |> ip_address_to_bit_array |> slice_network(bits),
  )

  bit_array.compare(a_bit_array, b_bit_array) |> Ok
}

fn slice_network(address: BitArray, count: Int) -> Result(BitArray, CidrError) {
  case address {
    <<network:bits-size(count), _address:bits>> -> network |> Ok
    _ -> Error(AddressSliceError(address:, count:))
  }
}

fn slice_address(address: BitArray, count: Int) -> Result(BitArray, CidrError) {
  case address {
    <<_network:bits-size(count), address:bits>> -> address |> Ok
    _ -> Error(AddressSliceError(address:, count:))
  }
}

/// returns the order of a to b
fn compare_ip_address_addresses(
  a: IpAddress,
  b: IpAddress,
  bits: Int,
) -> Result(order.Order, CidrError) {
  use a_bit_array <- result.try(
    a |> ip_address_to_bit_array |> slice_address(bits),
  )
  use b_bit_array <- result.try(
    b |> ip_address_to_bit_array |> slice_address(bits),
  )

  bit_array.compare(a_bit_array, b_bit_array) |> Ok
}

/// Retrieve the metadata for a given subnet.
///
/// ## Examples
///
/// ```gleam
/// let s1 = cidr.Subnet(
///     address: cidr.Ipv4(10, 0, 0, 0), netmask: cidr.NetworkMask(24))
/// cidr.metadata(s1)
/// -> SubnetMetadata(Ipv4(10, 0, 0, 0), Ipv4(10, 0, 0, 255), Ipv4(10, 0, 0, 1), Ipv4(10, 0, 0, 254), 254, 24, "0xFFFFFF00")
/// ```
pub fn metadata(subnet: Subnet) -> Result(SubnetMetadata, CidrError) {
  let address_bits = subnet.address |> ip_address_to_bit_array
  let prefix = subnet.netmask.count
  let network_bits_result = case address_bits {
    <<data:bits-size(prefix), _:bits>> -> {
      Ok(data)
    }
    _ ->
      Error(SubnetSliceError(
        subnet:,
        bitarray: address_bits,
        bitarray_length: prefix,
      ))
  }
  case subnet.address, network_bits_result {
    Ipv6(_a, _b, _c, _d, _e, _f, _g, _h), Ok(network_bits) -> {
      new_subnet_metadata(subnet, network_bits, 128)
    }
    Ipv4(_a, _b, _c, _d), Ok(network_bits) -> {
      new_subnet_metadata(subnet, network_bits, 32)
    }
    _, Error(e) -> Error(e)
  }
}

fn new_subnet_metadata(
  subnet: Subnet,
  network_bits: BitArray,
  prefix_size: Int,
) -> Result(SubnetMetadata, CidrError) {
  let prefix = subnet.netmask.count
  let hex_netmask = prefix |> cidr_prefix_length_to_netmask
  let address_size = prefix_size - prefix

  use network <- result.try(
    network_bits
    |> bit_array.append(bit_array_pad_zero(address_size))
    |> bit_array_to_ip_address,
  )
  use broadcast <- result.try(
    network_bits
    |> bit_array.append(bit_array_pad_one(address_size))
    |> bit_array_to_ip_address,
  )
  use first_host <- result.try(
    network_bits
    |> bit_array.append({
      bit_array_pad_zero(address_size) |> shift_left_bits(1, 1)
    })
    |> bit_array_to_ip_address,
  )
  use last_host <- result.try(
    network_bits
    |> bit_array.append({
      bit_array_pad_one(address_size) |> shift_left_bits(1, 0)
    })
    |> bit_array_to_ip_address,
  )
  use usable_hosts <- result.try(calculate_number_of_usable_hosts(address_size))

  SubnetMetadata(
    network:,
    broadcast:,
    first_host:,
    last_host:,
    usable_hosts:,
    prefix:,
    hex_netmask:,
  )
  |> Ok
}

/// Try to parse an IPV4 address and mask. Return the corresponding IPV4 subnet if the parsing succeeds.
/// If parsing an IPV4 subnet fails, then try to parse an IPV6 address and mask. Return the corresponding
/// IPV6 subnet if the parsing succeeds. If both parsing attempts fail, then returns both ParseErrors.
///
/// NOTE: this means that in the error case, you'll get an error for IPV4 **and for IPV6, even though you
/// are only trying to parse one or the other. However, the parsing will fail for both, and so both errors
/// are returned.
fn parse_address_and_mask_strings(
  address: String,
  mask_length: String,
) -> Result(Subnet, ParseError) {
  result.try_recover(parse_ipv4(address, mask_length), fn(ipv4_parse_error) {
    case parse_ipv6(address, mask_length) {
      Ok(subnet) -> Ok(subnet)
      Error(ipv6_parse_error) ->
        Error(ParseErrors([ipv4_parse_error, ipv6_parse_error]))
    }
  })
}

/// combine an address result and a mask result into a subnet result;
/// shared by the ipv4 and ipv6 parsers
fn subnet_from_parts(
  address: Result(IpAddress, ParseError),
  mask: Result(NetworkMask, ParseError),
) -> Result(Subnet, ParseError) {
  case address, mask {
    Ok(a), Ok(b) -> Ok(Subnet(a, b))
    Ok(_), Error(e) -> Error(e)
    Error(e), Ok(_) -> Error(e)
    Error(ea), Error(eb) -> Error(ParseErrors([ea, eb]))
  }
}

// ------------------------------------------------------------------
// internal ipv6 functions
// ------------------------------------------------------------------

/// parse an ipv6 address and mask
fn parse_ipv6(
  address: String,
  mask_length: String,
) -> Result(Subnet, ParseError) {
  subnet_from_parts(
    parse_ipv6_address_string(address),
    parse_ipv6_mask_string(mask_length),
  )
}

/// parse an ipv6 mask. valid values are 0 to 128.
///
fn parse_ipv6_mask_string(count: String) -> Result(NetworkMask, ParseError) {
  count
  |> int.parse
  |> result.map_error(MaskParseError)
  |> result.try(fn(bits) {
    case bits {
      b if b > ipv6_num_bits -> Error(MaskTooLargeParseError(bits))
      b if b < 0 -> Error(MaskTooSmallParseError(bits))
      _ -> Ok(NetworkMask(bits))
    }
  })
}

fn parse_ipv6_address_string(address: String) -> Result(IpAddress, ParseError) {
  let address_list = address |> string.split(ipv6_component_separator)
  let address_list_length = address_list |> list.length
  case address_list_length {
    l if l > ipv6_num_components -> Error(AddressTooManyComponentsParseError(l))
    l if l < ipv6_num_components -> Error(AddressTooFewComponentsParseError(l))
    _ -> parse_ipv6_address_string_components(address_list)
  }
}

fn parse_ipv6_address_string_components(
  ipv6_addresses: List(String),
) -> Result(IpAddress, ParseError) {
  case
    ipv6_addresses
    |> list.map(parse_ipv6_address_component_string)
    |> list.partition(result.is_error)
  {
    #([], results) -> results |> list.filter_map(fn(x) { x }) |> new_ipv6address
    #(errors, _) ->
      errors
      |> list.map(fn(x) { result.unwrap_error(x, or: UnknownParseError) })
      |> ParseErrors
      |> Error
  }
}

fn new_ipv6address(components: List(Int)) -> Result(IpAddress, ParseError) {
  let list_length = components |> list.length
  case components, list_length {
    [a, b, c, d, e, f, g, h], _ -> Ok(Ipv6(a, b, c, d, e, f, g, h))
    _, l if l > ipv6_num_components ->
      Error(AddressTooManyComponentsParseError(l))
    _, l if l < ipv6_num_components ->
      Error(AddressTooFewComponentsParseError(l))
    _, _ -> Error(UnknownParseError)
  }
}

fn parse_ipv6_address_component_string(
  component: String,
) -> Result(Int, ParseError) {
  case component {
    "" -> Ok(0)
    _ -> {
      component
      |> int.base_parse(16)
      |> result.map_error(fn(_) {
        AddressComponentStringToIntParseError(
          component
          |> string.slice(at_index: 0, length: ipv6_num_component_characters),
        )
      })
      |> result.try(fn(v) {
        case v {
          v if v < 0 -> Error(AddressComponentValueTooLargeParseError(v))
          v if v >= ipv6_address_component_max_size ->
            Error(AddressComponentValueTooLargeParseError(v))
          v -> Ok(v)
        }
      })
    }
  }
}

// ------------------------------------------------------------------
// internal ipv4 functions
// ------------------------------------------------------------------

/// parse an ipv4 address and mask
fn parse_ipv4(
  address: String,
  mask_length: String,
) -> Result(Subnet, ParseError) {
  subnet_from_parts(
    parse_ipv4_address_string(address),
    parse_ipv4_mask_string(mask_length),
  )
}

/// parse an ipv4 mask. valid values are 0 to 32.
///
fn parse_ipv4_mask_string(count: String) -> Result(NetworkMask, ParseError) {
  count
  |> int.parse
  |> result.map_error(MaskParseError)
  |> result.try(fn(bits) {
    case bits {
      b if b > ipv4_num_bits -> Error(MaskTooLargeParseError(bits))
      b if b < 0 -> Error(MaskTooSmallParseError(bits))
      _ -> Ok(NetworkMask(bits))
    }
  })
}

fn parse_ipv4_address_string(address: String) -> Result(IpAddress, ParseError) {
  let address_list = address |> string.split(ipv4_component_separator)
  let address_list_length = address_list |> list.length
  case address_list_length {
    l if l > ipv4_num_components -> Error(AddressTooManyComponentsParseError(l))
    l if l < ipv4_num_components -> Error(AddressTooFewComponentsParseError(l))
    _ -> parse_ipv4_address_string_components(address_list)
  }
}

fn parse_ipv4_address_string_components(
  ipv4_addresses: List(String),
) -> Result(IpAddress, ParseError) {
  case
    ipv4_addresses
    |> list.map(parse_ipv4_address_component_string)
    |> list.partition(result.is_error)
  {
    #([], results) -> results |> list.filter_map(fn(x) { x }) |> new_ipv4address
    #(errors, _) ->
      errors
      |> list.map(fn(x) { result.unwrap_error(x, or: UnknownParseError) })
      |> ParseErrors
      |> Error
  }
}

fn new_ipv4address(components: List(Int)) -> Result(IpAddress, ParseError) {
  let list_length = components |> list.length
  case components, list_length {
    [a, b, c, d], _ -> Ok(Ipv4(a, b, c, d))
    _, l if l > ipv4_num_components ->
      Error(AddressTooManyComponentsParseError(l))
    _, l if l < ipv4_num_components ->
      Error(AddressTooFewComponentsParseError(l))
    _, _ -> Error(UnknownParseError)
  }
}

fn parse_ipv4_address_component_string(
  component: String,
) -> Result(Int, ParseError) {
  component
  |> int.parse
  |> result.map_error(fn(_) {
    AddressComponentStringToIntParseError(
      component
      |> string.slice(at_index: 0, length: ipv4_num_component_characters),
    )
  })
  |> result.try(fn(v) {
    case v {
      v if v < 0 -> Error(AddressComponentValueTooLargeParseError(v))
      v if v >= ipv4_address_component_max_size ->
        Error(AddressComponentValueTooLargeParseError(v))
      v -> Ok(v)
    }
  })
}

fn ip_address_to_bit_array(address: IpAddress) -> BitArray {
  case address {
    Ipv6(a:, b:, c:, d:, e:, f:, g:, h:) -> {
      <<
        a:size(16),
        b:size(16),
        c:size(16),
        d:size(16),
        e:size(16),
        f:size(16),
        g:size(16),
        h:size(16),
      >>
    }
    Ipv4(a:, b:, c:, d:) -> {
      <<
        a:size(8),
        b:size(8),
        c:size(8),
        d:size(8),
      >>
    }
  }
}

fn bit_array_to_ip_address(b: BitArray) -> Result(IpAddress, CidrError) {
  case b {
    <<
      a:int-size(16),
      b:int-size(16),
      c:int-size(16),
      d:int-size(16),
      e:int-size(16),
      f:int-size(16),
      g:int-size(16),
      h:int-size(16),
    >> -> {
      Ok(Ipv6(a, b, c, d, e, f, g, h))
    }
    <<a:int-size(8), b:int-size(8), c:int-size(8), d:int-size(8)>> -> {
      Ok(Ipv4(a, b, c, d))
    }
    _ -> Error(MalformedBitArray)
  }
}

/// computed with exact integer arithmetic; a float would lose
/// precision above 2**53, e.g. for ipv6 /64 subnets
fn calculate_number_of_usable_hosts(
  address_size: Int,
) -> Result(Int, CidrError) {
  case address_size {
    0 -> 0 |> Ok
    1 -> 2 |> Ok
    2 -> 2 |> Ok
    _ ->
      case address_size > 0 && address_size <= 128 {
        True -> two_pow(address_size) - 2 |> Ok
        False -> Error(NetworkSizeParseError(Nil))
      }
  }
}

/// 2**n, exact on the erlang target (arbitrary precision ints)
fn two_pow(n: Int) -> Int {
  do_two_pow(n, 1)
}

fn do_two_pow(n: Int, acc: Int) -> Int {
  case n {
    0 -> acc
    _ -> do_two_pow(n - 1, acc * 2)
  }
}

fn increment_ip_address(address: IpAddress) -> Result(IpAddress, CidrError) {
  case address {
    Ipv6(a:, b:, c:, d:, e:, f:, g:, h:) -> {
      let res =
        [a, b, c, d, e, f, g, h]
        |> list.reverse
        |> increment_items(1, ipv6_address_component_max_size)
      case res {
        Ok([a, b, c, d, e, f, g, h]) -> {
          Ok(Ipv6(a, b, c, d, e, f, g, h))
        }
        Error(e) -> Error(e)
        _ -> Error(IncrementIpAddressError)
      }
    }
    Ipv4(a:, b:, c:, d:) -> {
      let res =
        [a, b, c, d]
        |> list.reverse
        |> increment_items(1, ipv4_address_component_max_size)
      case res {
        Ok([a, b, c, d]) -> {
          Ok(Ipv4(a, b, c, d))
        }
        Error(e) -> Error(e)
        _ -> Error(IncrementIpAddressError)
      }
    }
  }
}

fn increment_items(
  items: List(Int),
  x: Int,
  max_value: Int,
) -> Result(List(Int), CidrError) {
  do_increment_items(items, x, max_value, [])
}

/// `accum` is built with `list.append([head], accum)` so the processed
/// items emerge in their original (pre-`list.reverse`) order
fn do_increment_items(
  items: List(Int),
  x: Int,
  max_value: Int,
  accum: List(Int),
) -> Result(List(Int), CidrError) {
  case items {
    [] -> accum |> Ok
    [head, ..tail] -> {
      let head = head + x
      case head >= max_value {
        True -> {
          let carry = head / max_value
          do_increment_items(
            tail,
            carry,
            max_value,
            list.append([head % max_value], accum),
          )
        }
        False ->
          do_increment_items(tail, 0, max_value, list.append([head], accum))
      }
    }
  }
}

fn shift_left(b: BitArray, val: Int) -> BitArray {
  case b {
    <<_start:size(1), rest:bits>> -> <<rest:bits, val:size(1)>>
    _ -> b
  }
}

fn shift_left_bits(b: BitArray, count: Int, val: Int) {
  case count {
    0 -> b
    c if c > 0 -> shift_left_bits(shift_left(b, val), c - 1, val)
    _ -> b
  }
}

/// ipv4 prefixes (0..32) render as 8 hex chars, ipv6 prefixes
/// (33..128) as 32 hex chars
fn cidr_prefix_length_to_netmask(prefix_length: Int) -> String {
  case prefix_length {
    p if p >= 0 && p <= 32 ->
      case bit_array.base16_decode("FFFFFFFF") {
        Ok(b) -> {
          "0x"
          <> shift_left_bits(b, 32 - p, 0)
          |> bit_array.base16_encode
        }
        Error(_) -> "0xERROR"
      }
    p if p > 32 && p <= 128 ->
      case bit_array.base16_decode("FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF") {
        Ok(b) -> {
          "0x"
          <> shift_left_bits(b, 128 - p, 0)
          |> bit_array.base16_encode
        }
        Error(_) -> "0xERROR"
      }
    _ -> "0xERROR"
  }
}

fn bit_array_pad_zero(count: Int) -> BitArray {
  do_bit_array_pad_zero(count, <<>>)
}

fn do_bit_array_pad_zero(count: Int, accum: BitArray) -> BitArray {
  case count {
    0 -> accum
    _ ->
      do_bit_array_pad_zero(count - 1, bit_array.append(accum, <<0:size(1)>>))
  }
}

fn bit_array_pad_one(count: Int) -> BitArray {
  do_bit_array_pad_one(count, <<>>)
}

fn do_bit_array_pad_one(count: Int, accum: BitArray) -> BitArray {
  case count {
    0 -> accum
    _ -> do_bit_array_pad_one(count - 1, bit_array.append(accum, <<1:size(1)>>))
  }
}
