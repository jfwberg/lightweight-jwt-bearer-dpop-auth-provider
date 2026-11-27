// Probe whether the configured authorization server issues a nonce without an assertion.
// This sends no access token and does not change the Named Credential session.
JwtBearerDPoPAuthProvider__mdt configuration = JwtBearerDPoPAuthProvider__mdt.getInstance('Home_Org');
Assert.isNotNull(configuration, 'Missing Home_Org configuration');
String certificateName = configuration.DPoP_Certificate_Name__c.trim();
String endpoint = configuration.Token_Endpoint_URL__c.trim();
Assert.isTrue(endpoint.startsWith('https://'), 'Configure a full HTTPS token endpoint.');

// Direct callout deliberately bypasses OAuth token injection and refresh.
// A Remote Site Setting for the configured authorization server must allow this request.
HttpRequest req = new HttpRequest();
req.setEndpoint(endpoint);
req.setMethod('POST');
req.setHeader('Content-Type', 'application/x-www-form-urlencoded');
req.setHeader('Accept', 'application/json');
req.setHeader('DPoP', oauth.DPoPProof.token('POST', endpoint, certificateName, null));
// Deliberately omit assertion: this tests whether nonce issuance precedes
// JWT bearer credential validation. A token must never be issued here.
req.setBody('grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Ajwt-bearer');

HttpResponse res = new Http().send(req);
String nonce = oauth.DPoPResponse.nonce(res);
System.debug('Nonce probe endpoint: ' + endpoint);
System.debug('Nonce probe HTTP status: ' + res.getStatusCode());
System.debug('Nonce probe DPoP-Nonce: ' + nonce);
System.debug('Nonce probe WWW-Authenticate: ' + res.getHeader('WWW-Authenticate'));

Map<String,Object> responseBody = (Map<String,Object>) JSON.deserializeUntyped(res.getBody());
Boolean unexpectedToken = responseBody.containsKey('access_token');
for (String field : new List<String>{'access_token', 'refresh_token', 'id_token', 'ui_sid'}) {
    if (responseBody.containsKey(field)) {
        responseBody.put(field, '[REDACTED]');
    }
}
System.debug('Nonce probe response body: ' + JSON.serialize(responseBody));
Assert.isFalse(unexpectedToken, 'Unexpected access token issued without an assertion');

Boolean issuedNonce = res.getStatusCode() == 400 &&
    responseBody.get('error') == 'use_dpop_nonce' && String.isNotBlank(nonce);
System.debug('Nonce obtainable without assertion: ' + issuedNonce);
// A negative result is useful evidence, so do not assert that this must succeed.
