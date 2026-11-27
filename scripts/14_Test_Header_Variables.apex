// Echo-only example of the reusable formula builder. Use a trusted echo service.
// Point this test Named Credential at the full echo URL before running.
String namedCredentialName = 'oauth__Home_Org';
String certificateName = 'smallCert';
String targetUrl = 'https://prod.pineapple.tools/api/echo';
Assert.areEqual(targetUrl, ConnectApi.NamedCredentials.getNamedCredential(namedCredentialName).calloutUrl,
    'This echo test requires a Named Credential pointing at the exact echo URL.');

HttpRequest req = new HttpRequest();
req.setEndpoint('callout:' + namedCredentialName);
req.setMethod('GET');
req.setHeader('X-Probe-Literal', '{!\'formula-ok\'}');
req.setHeader('X-Probe-Endpoint', targetUrl);
req.setHeader('Authorization', oauth.DPoPProof.authorizationFormula());
// No server nonce is needed to inspect a proof at the echo service. Real Salesforce
// calls use the stored nonce as demonstrated in 16_Test_DPoP_Resource.apex.
req.setHeader('DPoP', oauth.DPoPProof.forNamedCredential('GET', targetUrl, certificateName, null));
HttpResponse res = new Http().send(req);
System.debug('Status: ' + res.getStatusCode());
// Inspect output only in the trusted echo service: its response can contain tokens.
