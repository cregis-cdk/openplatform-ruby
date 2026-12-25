# frozen_string_literal: true

require_relative 'test_helper'

class SignatureTest < Minitest::Test
  include TestSupport

  Signature = CregisCdk::OpenPlatform::Signature

  TIMESTAMP = 1_742_947_200
  NONCE = 'abc123def456'

  def test_md5_matches_known_vectors
    assert_equal '99914b932bd37a50b983c5e7c90ae93b', Signature.md5('{}')
    assert_equal 'a7353f7cddce808de0032747a0b7be50', Signature.md5('{"key":"value"}')
  end

  def test_generate_nonce_defaults_to_32_alphanumeric_chars
    assert_match(/\A[A-Za-z0-9]{32}\z/, Signature.generate_nonce)
  end

  def test_generate_nonce_respects_custom_length
    assert_match(/\A[A-Za-z0-9]{16}\z/, Signature.generate_nonce(16))
  end

  def test_generate_nonce_is_random
    refute_equal Signature.generate_nonce, Signature.generate_nonce
  end

  def test_get_timestamp_returns_unix_seconds
    assert_in_delta Time.now.to_i, Signature.get_timestamp, 1
  end

  def test_valid_uuid
    assert Signature.valid_uuid?(APP_ID)
    refute Signature.valid_uuid?('not-a-uuid')
    refute Signature.valid_uuid?('')
    refute Signature.valid_uuid?(nil)
  end

  def test_basic_signature_accepts_camel_case_hash
    sig = Signature.calculate_basic_signature(
      'appId' => APP_ID,
      'appSecret' => APP_SECRET,
      'timestamp' => TIMESTAMP,
      'nonce' => NONCE,
      'business' => { key: 'value' }
    )
    assert_equal 'ef2f001fc1afbd56b4008bef79bda694', sig
  end

  def test_resource_signature_accepts_camel_case_hash
    sig = Signature.calculate_resource_signature(
      'appId' => APP_ID,
      'appSecret' => APP_SECRET,
      'authorizationId' => AUTHORIZATION_ID,
      'timestamp' => TIMESTAMP,
      'nonce' => NONCE,
      'business' => { key: 'value' }
    )
    assert_equal '68002763ce9a8b5ca6f5a2d9199056d6', sig
  end

  def test_basic_signature_matches_node_golden_vector
    sig = Signature.calculate_basic_signature(
      app_id: APP_ID,
      app_secret: APP_SECRET,
      timestamp: TIMESTAMP,
      nonce: NONCE,
      business: { key: 'value' }
    )
    assert_equal 'ef2f001fc1afbd56b4008bef79bda694', sig
  end

  def test_resource_signature_matches_node_golden_vector
    sig = Signature.calculate_resource_signature(
      app_id: APP_ID,
      app_secret: APP_SECRET,
      authorization_id: AUTHORIZATION_ID,
      timestamp: TIMESTAMP,
      nonce: NONCE,
      business: { key: 'value' }
    )
    assert_equal '68002763ce9a8b5ca6f5a2d9199056d6', sig
    refute_equal basic_sig({ key: 'value' }), sig
  end

  def test_basic_signature_is_key_order_independent
    assert_equal basic_sig(a: 1, b: 2), basic_sig(b: 2, a: 1)
  end

  def test_sorts_keys_inside_objects_nested_in_arrays
    a = basic_sig(
      coinIds: [{ coinId: 'CLCC', network: 'ethereum-sepolia' }],
      primaryManager: [{ unitId: 1, coinId: 'CLCC' }]
    )
    b = basic_sig(
      primaryManager: [{ coinId: 'CLCC', unitId: 1 }],
      coinIds: [{ network: 'ethereum-sepolia', coinId: 'CLCC' }]
    )
    assert_equal a, b
  end

  def test_preserves_array_element_order
    a = basic_sig(items: [{ i: 1 }, { i: 2 }])
    b = basic_sig(items: [{ i: 2 }, { i: 1 }])
    refute_equal a, b
  end

  def test_empty_business_hash_serializes_to_empty_json_object
    assert_equal '{}', Signature.serialize_with_sorted_keys({})
    assert_equal Signature.md5('{}'), Signature.md5(Signature.serialize_with_sorted_keys({}))
  end

  def test_nil_values_are_dropped_from_objects
    assert_equal '{"a":1}', Signature.serialize_with_sorted_keys(a: 1, b: nil)
    assert_equal basic_sig(a: 1), basic_sig(a: 1, b: nil)
  end

  def test_nil_inside_array_becomes_empty_object
    assert_equal '[{}]', Signature.serialize_with_sorted_keys([nil])
    assert_equal '{"items":[{},1]}', Signature.serialize_with_sorted_keys(items: [nil, 1])
  end

  def test_symbol_keys_are_stringified
    assert_equal '{"a":1,"b":2}', Signature.serialize_with_sorted_keys(b: 2, a: 1)
  end

  def test_chinese_characters_are_not_escaped
    assert_equal '{"name":"中文"}', Signature.serialize_with_sorted_keys(name: '中文')
  end

  def test_string_escaping_matches_javascript
    expected = '{"ctrl":"\\u0001\\n\\t","quote":"a\\"b\\\\c/d"}'
    actual = Signature.serialize_with_sorted_keys(
      quote: "a\"b\\c/d",
      ctrl: [1, 10, 9].pack('U*')
    )
    assert_equal expected, actual
  end

  def test_numbers_are_serialized_like_javascript_json_stringify
    business = {
      amount: 100.0,
      tiny: 1e-7,
      big: 1e21,
      zero: -0.0,
      small: 0.000001,
      half: 2.5
    }
    assert_equal(
      '{"amount":100,"big":1e+21,"half":2.5,"small":0.000001,"tiny":1e-7,"zero":0}',
      Signature.serialize_with_sorted_keys(business)
    )
  end

  def test_utf16_key_order_matches_javascript
    # U+1F600 (surrogate pair D83D DE00) sorts before U+E000 in UTF-16.
    emoji = [0x1F600].pack('U')
    private_use = [0xE000].pack('U')
    serialized = Signature.serialize_with_sorted_keys(emoji => 1, private_use => 2)
    assert_equal "{\"#{emoji}\":1,\"#{private_use}\":2}", serialized
  end

  def test_complex_business_matches_node_golden_vector
    business = {
      name: '中文',
      quote: "a\"b\\c/d",
      ctrl: [1, 10, 9].pack('U*'),
      amount: 100.0,
      tiny: 1e-7,
      big: 1e21,
      zero: -0.0,
      nested: [{ b: 2, a: 1, drop: nil }, { z: 1, y: [3, nil] }],
      dropMe: nil,
      flag: false
    }
    assert_equal 'fc7ffaf529278163b1d090edf3462675', basic_sig(business)
    assert_equal '30c2228cffb2fdf6af5763ad67c3c75b', resource_sig(business)
  end

  def test_build_basic_info
    info = Signature.build_basic_info(
      app_id: APP_ID,
      app_secret: APP_SECRET,
      timestamp: TIMESTAMP,
      nonce: NONCE,
      business: { key: 'value' }
    )
    assert_equal(
      {
        'appId' => APP_ID,
        'timestamp' => TIMESTAMP,
        'nonce' => NONCE,
        'signature' => 'ef2f001fc1afbd56b4008bef79bda694'
      },
      info
    )
    assert_equal %w[appId timestamp nonce signature], info.keys
  end

  def test_build_basic_info_with_authorization
    info = Signature.build_basic_info_with_authorization(
      app_id: APP_ID,
      app_secret: APP_SECRET,
      authorization_id: AUTHORIZATION_ID,
      timestamp: TIMESTAMP,
      nonce: NONCE,
      business: { key: 'value' }
    )
    assert_equal AUTHORIZATION_ID, info['authorizationId']
    assert_equal '68002763ce9a8b5ca6f5a2d9199056d6', info['signature']
    assert_equal %w[appId timestamp nonce signature authorizationId], info.keys
  end

  def test_timestamp_valid
    now = Signature.get_timestamp
    assert Signature.timestamp_valid?(now)
    assert Signature.timestamp_valid?(now - 299)
    refute Signature.timestamp_valid?(now - 302)
    refute Signature.timestamp_valid?(nil)
  end

  private

  def basic_sig(business)
    Signature.calculate_basic_signature(
      app_id: APP_ID,
      app_secret: APP_SECRET,
      timestamp: TIMESTAMP,
      nonce: NONCE,
      business: business
    )
  end

  def resource_sig(business)
    Signature.calculate_resource_signature(
      app_id: APP_ID,
      app_secret: APP_SECRET,
      authorization_id: AUTHORIZATION_ID,
      timestamp: TIMESTAMP,
      nonce: NONCE,
      business: business
    )
  end
end
