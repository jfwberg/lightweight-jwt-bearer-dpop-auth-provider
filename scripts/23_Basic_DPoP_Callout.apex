// Existing authenticated Named Credential: opaque token, header formulas on, automatic Authorization off.
String namedCredentialName  = 'Home_Org';
String resourcePath         = '/services/data/latest/limits';

// Fetch the metadata record to get the info we need for the DPoP
oauth__JwtBearerDPoPAuthProvider__mdt config = oauth__JwtBearerDPoPAuthProvider__mdt.getInstance('Home_Org');
String dpopCertificateName  = config.oauth__DPoP_Certificate_Name__c.trim();

// Resolve the actual resource URL used by the Named Credential for the DPoP proof.
String resourceBaseUrl      = ConnectApi.NamedCredentials.getNamedCredential(namedCredentialName).calloutUrl.removeEnd('/');

// Use the same configuration values as the provider for the nonce context.
String authProviderName     = config.oauth__Auth_Provider_Name__c.trim();
String jwtIssuer            = config.oauth__JWT_Issuer__c.trim();

// Token endpoint origin only: scheme, host and non-default port; no path or query.
Url tokenEndpoint   = new Url(config.oauth__Token_Endpoint_URL__c.trim());
Integer port        = tokenEndpoint.getPort();
String tokenOrigin  = tokenEndpoint.getProtocol() + '://' + tokenEndpoint.getHost() +((port != -1 && port != 443) ? ':' + port : '');
Boolean perUserMode = config.oauth__Enable_Per_User_Mode__c;


// Create a Nonce Context
oauth.NonceContext context = oauth.NonceStore.createContext(
    'jwt-bearer-dpop',
    authProviderName,
    jwtIssuer,
    tokenOrigin,
    oauth.DPoPKey.thumbprintFromCertificate(dpopCertificateName)
);

// Get the nonce value
oauth.NonceValue nonce = perUserMode ? 
    oauth.NonceStore.read(context) : 
    oauth.NonceStore.readShared(context)
;


// Setup the Request
HttpRequest request = new HttpRequest();
request.setEndpoint('callout:' + namedCredentialName + resourcePath);
request.setMethod('GET');
request.setHeader(
    'Authorization',
    oauth.DPoPProof.authorizationFormula()
);
request.setHeader(
    'DPoP', 
    oauth.DPoPProof.forNamedCredential(
        'GET',
        resourceBaseUrl + resourcePath,
        dpopCertificateName,
        nonce?.getNonce()
    )
);

// Execute the reponse and read the body
HttpResponse response = new Http().send(request);
System.debug(response.getBody());
System.debug(response.getStatusCode());