-- SPDX-License-Identifier: MIT
local test = require "core.test"

if PLATFORM ~= "Windows" then
  test.skip("Windows CNG cryptography", "Requires Windows")
  return
end

local crypto = require "auth_crypto"
local function bytes(hex)
  return (hex:gsub("(%x%x)", function(pair) return string.char(tonumber(pair, 16)) end))
end

test.test("CNG provides secure random bytes and the expected SHA-256 digest", function()
  local random = assert(crypto.random(32))
  test.equal(#random, 32)
  test.not_equal(random, assert(crypto.random(32)))
  test.equal(crypto.sha256("abc"), bytes("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"))
end)

test.test("CNG verifies a known RS256 fixture and rejects tampering", function()
  local modulus = bytes(
    "ac00e396221e003497e26b9ebf78f69441447d56e4a310fc32c838e0e299f0e9"
    .. "28081ba249bbe3458b206c09ffcbe0add23b0d69fe0784a7b388364a976cd19b"
    .. "dfa6c05b7bc681ae1072b74efc46d1a024115fcf774a8190f82c08aa55904201"
    .. "978de03f017c812285de1ffc51af0b6dcd776acbea44e0b00fde012dc7606402"
    .. "1f383ff8e77fe4fbc2c45156127494dee5c5b6678b3be500c7139a7eb3091df2"
    .. "22e1e6bc7c48aa556db8079e34a41031deec1e15931de45e918d187503854d78"
    .. "c7e1a5bcc0f518158ee40c45ef9304754800362ca7b3dd00f73e2e68f2b28f11"
    .. "13afaad30c25a01b800c6c6d365ffd6316b3bbcff6b995093ce91a4ba65ebb9f"
  )
  local signature = bytes(
    "87542559bb04c647b2c23ce9452019e6f25aacd17dd851fefbf0af33aa8e4beb"
    .. "f219c3ada06cc16101eeb1fdc1545225592b254371cd639f3961451b7dc1f118"
    .. "c1b05742f8ca26205ef9ef6072efa40e08175e807dd8c32f246f115003cc1294"
    .. "653542c89e16f6a3a4e676be35f8f4858eafdbd71328d7ba2b75dc155287caa8"
    .. "19af7661ed5a1785f0cc948fe2b547a885b8569d6ba0adcf19ce0e854cd87119"
    .. "e5fb386722a8fcce842532875ac13fe01debc983e557f80e9800d4d9d0508120"
    .. "1a47368b908522e2c8a8f5d7ef128fe987106e54e2134c57176cd14fc26ccf54"
    .. "9149fce21812ba113d6b596c85ba4bcc584e466fdb55a1cb3a34cf23521cffcb"
  )
  local exponent = bytes("010001")
  test.ok(crypto.verify_rs256("Pragtical RT RS256 fixture", signature, modulus, exponent))
  test.not_ok(crypto.verify_rs256("changed", signature, modulus, exponent))
  test.not_ok(crypto.verify_rs256("Pragtical RT RS256 fixture", signature:sub(2), modulus, exponent))
end)
