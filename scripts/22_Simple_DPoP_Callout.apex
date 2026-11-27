/**
 * Simple DPoP callout using an existing Auth Provider and Named Credential.
 * Authenticate with an opaque access token first and allow nonce-event delivery.
 * This example provisions no metadata and performs no automatic resource retry.
 */
class DPoPCalloutExample {
    public ConnectApi.NamedCredential credential;
    public String certificateName;
    public String nonce;

    /**
     * Validate the local DPoP configuration before constructing the request.
     * The stored access token is intentionally inaccessible: these assertions
     * cannot establish its format, length, validity or successful authentication.
     */
    public void validateConfiguration(String namedCredentialName, String configurationName) {
        Assert.isTrue(String.isNotBlank(namedCredentialName), 'Named Credential name is required.');
        Assert.isTrue(String.isNotBlank(configurationName), 'Configuration record name is required.');

        JwtBearerDPoPAuthProvider__mdt configuration =
            JwtBearerDPoPAuthProvider__mdt.getInstance(configurationName);
        Assert.isNotNull(configuration, 'Missing Auth Provider configuration: ' + configurationName);
        Assert.isTrue(configuration.Enable_DPoP__c, 'Enable DPoP in the Auth Provider configuration.');
        Assert.areEqual(configurationName, configuration.Auth_Provider_Name__c?.trim(),
            'Configuration name must match the Auth Provider name.');
        Assert.isTrue(String.isNotBlank(configuration.JWT_Issuer__c), 'JWT Issuer is required.');
        Assert.isTrue(String.isNotBlank(configuration.JWT_Audience__c), 'JWT Audience is required.');
        Assert.isTrue(String.isNotBlank(configuration.JWT_Signing_Certificate_Name__c),
            'JWT signing certificate name is required.');
        Assert.isTrue(configuration.Enable_Per_User_Mode__c || String.isNotBlank(configuration.JWT_Subject__c),
            'JWT Subject is required for named-principal mode.');

        certificateName = configuration.DPoP_Certificate_Name__c?.trim();
        Assert.isTrue(String.isNotBlank(certificateName), 'DPoP certificate name is required.');
        Assert.isTrue(String.isNotBlank(configuration.Token_Endpoint_URL__c), 'Token endpoint is required.');
        Url tokenEndpoint = new Url(configuration.Token_Endpoint_URL__c.trim());
        Assert.areEqual('https', tokenEndpoint.getProtocol(), 'Token endpoint must use HTTPS.');
        Assert.isTrue(String.isNotBlank(tokenEndpoint.getHost()), 'Token endpoint must have a host.');

        credential = ConnectApi.NamedCredentials.getNamedCredential(namedCredentialName);
        Assert.isNotNull(credential, 'Missing Named Credential: ' + namedCredentialName);
        Assert.isNotNull(credential.calloutOptions, 'Missing Named Credential callout options.');
        Assert.isFalse(credential.calloutOptions.generateAuthorizationHeader,
            'Disable Generate Authorization Header; this example supplies Authorization: DPoP.');
        Assert.isTrue(credential.calloutOptions.allowMergeFieldsInHeader,
            'Enable formulas / merge fields in HTTP headers.');
        Assert.isTrue(String.isNotBlank(credential.calloutUrl), 'Named Credential resource URL is required.');
        Assert.areEqual('https', new Url(credential.calloutUrl).getProtocol(), 'Resource URL must use HTTPS.');

        Decimal ttl = configuration.DPoP_Nonce_TTL_Seconds__c;
        Assert.isTrue(ttl == null || (ttl >= 1 && ttl <= 86400),
            'Nonce retention must be between 1 and 86400 seconds.');

        // Match the provider's nonce context. Key lookup also checks certificate access.
        Integer port = tokenEndpoint.getPort();
        String origin = tokenEndpoint.getProtocol() + '://' + tokenEndpoint.getHost() +
            ((port != -1 && port != 443) ? ':' + port : '');
        oauth.NonceContext context = oauth.NonceStore.createContext('jwt-bearer-dpop',
            configuration.Auth_Provider_Name__c.trim(), configuration.JWT_Issuer__c.trim(),
            origin, oauth.DPoPKey.thumbprintFromCertificate(certificateName));
        oauth.NonceValue storedNonce = configuration.Enable_Per_User_Mode__c
            ? oauth.NonceStore.read(context) : oauth.NonceStore.readShared(context);
        // A nonce is optional: the server can challenge a request if one is needed.
        nonce = storedNonce?.getNonce();
    }
}

// Change these identifiers to match the existing integration.
String namedCredentialName = 'oauth__Home_Org';
String configurationName = 'Home_Org';
String resourcePath = '/services/data/v68.0/limits';

DPoPCalloutExample example = new DPoPCalloutExample();
example.validateConfiguration(namedCredentialName, configurationName);

String baseUrl = example.credential.calloutUrl;
while (baseUrl.endsWith('/')) { baseUrl = baseUrl.substring(0, baseUrl.length() - 1); }

HttpRequest request = new HttpRequest();
request.setEndpoint('callout:' + namedCredentialName + resourcePath);
request.setMethod('GET');
request.setHeader('Accept', 'application/json');
request.setHeader('Authorization', oauth.DPoPProof.authorizationFormula());
request.setHeader('DPoP', oauth.DPoPProof.forNamedCredential(
    'GET', baseUrl + resourcePath, example.certificateName, example.nonce
));

HttpResponse response = new Http().send(request);
System.debug('Resource HTTP status: ' + response.getStatusCode());
Assert.areEqual(200, response.getStatusCode(),'Expected HTTP 200. Use script 16 to investigate nonce challenges or token renewal.');