// Enable JWT-based access tokens on the existing ECA first.
// This tests a newly issued token; it does not replace the Named Credential's token.
// Reauthenticate the Named Credential separately before running script 16.
String configurationName = 'Home_Org';
JwtBearerDPoPAuthProvider__mdt configuration = JwtBearerDPoPAuthProvider__mdt.getInstance(configurationName);
Assert.isNotNull(configuration, 'Missing Auth Provider configuration');
Assert.isTrue(configuration.Enable_DPoP__c, 'Enable DPoP before running this test');
Map<String,String> providerConfiguration = new Map<String,String>();
for(String fieldName : configuration.getPopulatedFieldsAsMap().keySet()){
    providerConfiguration.put(fieldName, String.valueOf(configuration.get(fieldName)));
}
Auth.OAuthRefreshResult result = new JwtBearerDPoPAuthProvider().refresh(providerConfiguration, UserInfo.getUserId());
Assert.isNotNull(result, 'Provider returned no response');
Assert.isTrue(String.isNotBlank(result.accessToken), 'Token exchange failed');

// Inspect structure and length only. Do not log tokens, JWT claims, or full response objects.
List<String> segments = result.accessToken.split('\\.');
Integer authorizationLength = 'DPoP '.length() + result.accessToken.length();
System.debug('Access token characters: ' + result.accessToken.length());
System.debug('DPoP Authorization header characters: ' + authorizationLength);
System.debug('Exceeds Named Credential formula output limit: ' + (authorizationLength > 1300));
System.debug('ath characters: ' + oauth.DPoPEncoding.hashToken(result.accessToken).length());
Assert.areEqual(3, segments.size(), 'Expected a JWT access token; check the ECA setting and fresh token issuance.');
Map<String,Object> header = (Map<String,Object>) JSON.deserializeUntyped(oauth.DPoPEncoding.decode(segments[0]).toString());
Map<String,Object> claims = (Map<String,Object>) JSON.deserializeUntyped(oauth.DPoPEncoding.decode(segments[1]).toString());
Assert.isNotNull(header, 'JWT header must be a JSON object');
Assert.isNotNull(claims, 'JWT payload must be a JSON object');
Assert.isTrue(authorizationLength <= 1300,
    'JWT issuance succeeded, but the DPoP Authorization value exceeds the 1300-character formula limit.');
System.debug('JWT issuance and size checks passed. Reauthenticate the Named Credential, then run script 16 for the resource test.');
