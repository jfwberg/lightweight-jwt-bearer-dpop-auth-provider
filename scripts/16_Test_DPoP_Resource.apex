// Configure only these integration identifiers. No exported JWK or hardcoded nonce.
// Generate Authorization Header must be OFF; header formulas must be enabled.
String namedCredentialName = 'oauth__Home_Org10';
String configurationName = 'Home_Org10';

// String resourcePath = '/services/data/v68.0/limits';
// https://page-saas-945-dev-ed.scratch.my.salesforce.com

String resourcePath = '/api/echo';
// https://prod.pineapple.tools




String method = 'GET';

JwtBearerDPoPAuthProvider__mdt configuration = JwtBearerDPoPAuthProvider__mdt.getInstance(configurationName);
Assert.isNotNull(configuration, 'Missing Auth Provider configuration');
String certificateName = configuration.DPoP_Certificate_Name__c?.trim();
ConnectApi.NamedCredential credential = ConnectApi.NamedCredentials.getNamedCredential(namedCredentialName);
Assert.isFalse(credential.calloutOptions.generateAuthorizationHeader,
    'Disable Generate Authorization Header on the Named Credential so it does not replace Authorization: DPoP.');
Assert.isTrue(credential.calloutOptions.allowMergeFieldsInHeader,
    'Enable header formulas on the Named Credential before running the DPoP test.');
String baseUrl = credential.calloutUrl;
while (baseUrl.endsWith('/')) { baseUrl = baseUrl.substring(0, baseUrl.length() - 1); }
String targetUrl = baseUrl + resourcePath;

// The store is keyed by the token endpoint origin, not its full path.
Url tokenEndpoint = new Url(configuration.Token_Endpoint_URL__c.trim());
Integer tokenPort = tokenEndpoint.getPort();
String tokenOrigin = tokenEndpoint.getProtocol() + '://' + tokenEndpoint.getHost() +
    ((tokenPort != -1 && tokenPort != 443) ? ':' + tokenPort : '');
oauth.NonceContext context = oauth.NonceStore.createContext('jwt-bearer-dpop',
    configuration.Auth_Provider_Name__c?.trim(), configuration.JWT_Issuer__c?.trim(),
    tokenOrigin, oauth.DPoPKey.thumbprintFromCertificate(certificateName));
oauth.NonceValue storedNonce = configuration.Enable_Per_User_Mode__c ? oauth.NonceStore.read(context) : oauth.NonceStore.readShared(context);
// A server can issue a DPoP token without requiring a nonce.
String nonce = storedNonce?.getNonce();
System.debug('Stored nonce valid until: ' + storedNonce?.getExpiresAt());

for (Integer attempt = 0; attempt < 2; attempt++) {
    
    HttpRequest req = new HttpRequest();
    req.setEndpoint('callout:' + namedCredentialName + resourcePath);
    req.setMethod(method);
    req.setHeader('Accept', 'application/json');
    req.setHeader('Authorization', oauth.DPoPProof.authorizationFormula());
    req.setHeader('DPoP', oauth.DPoPProof.forNamedCredential(method, targetUrl, certificateName, nonce));

    req.setHeader('X-Probe-Token', '{!$Credential.OAuthToken}');
    
    
    HttpResponse res = new Http().send(req);
    System.debug('Attempt: ' + (attempt + 1) + ', target: ' + targetUrl);
    System.debug('Status: ' + res.getStatusCode());
    System.debug('Body: ' + res.getBody());
    System.debug('DPoP-Nonce present: ' + String.isNotBlank(oauth.DPoPResponse.nonce(res)));
    System.debug('WWW-Authenticate: ' + res.getHeader('WWW-Authenticate'));
    if (attempt == 0 && oauth.DPoPResponse.isNonceChallenge(res) && String.isNotBlank(oauth.DPoPResponse.nonce(res))) {
        nonce = oauth.DPoPResponse.nonce(res);
        continue; // Regenerate the entire proof, including native jti and iat.
    }
    if (res.getStatusCode() == 401 && res.getBody() != null && res.getBody().contains('"INVALID_SESSION_ID"')) {
        Assert.fail('Resource session rejected. If the log shows automatic token renewal inside Http.send(), ' +
            'rerun this script in a NEW transaction after nonce-event delivery so it reads the stored nonce ' +
            'and generates a fresh proof. If it still fails, investigate the token/header/key binding.');
    }
    Assert.areEqual(200, res.getStatusCode(), 'Resource call failed; inspect response diagnostics.');
    break;
}
