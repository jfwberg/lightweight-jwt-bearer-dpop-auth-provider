// Exercise the provider's JWT bearer renewal path, including nonce publication.
// This does not replace the OAuth token held by the Named Credential. The token
// returned here is deliberately discarded without logging it. Resource testing
// uses the Named Credential's existing token bound to the same DPoP key.
JwtBearerDPoPAuthProvider__mdt configuration = JwtBearerDPoPAuthProvider__mdt.getInstance('Home_Org');
Assert.isNotNull(configuration, 'Missing Home_Org configuration');
Assert.isTrue(configuration.Enable_DPoP__c, 'Enable DPoP before running this test');
Map<String,String> providerConfiguration = new Map<String,String>();
for (String fieldName : configuration.getPopulatedFieldsAsMap().keySet()) {
    providerConfiguration.put(fieldName, String.valueOf(configuration.get(fieldName)));
}
Auth.OAuthRefreshResult result = new JwtBearerDPoPAuthProvider().refresh(providerConfiguration, UserInfo.getUserId());
Assert.isNotNull(result, 'Provider returned no token response');
Assert.isTrue(String.isNotBlank(result.accessToken), 'JWT bearer exchange failed');
System.debug('JWT bearer token acquired. Any supplied nonce was submitted for publication. Token value omitted.');
