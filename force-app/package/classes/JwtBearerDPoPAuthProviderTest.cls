/**
 * @author      Justus van den Berg (jfwberg@gmail.com)
 * @date        October 2023 
 * @copyright   (c) 2023 Justus van den Berg
 * @license     MIT (See LICENSE file in the project root)
 * @description Class for testing the JwtBearerDPoPAuthProvider Methods
 */
@IsTest
private with sharing class JwtBearerDPoPAuthProviderTest{
    
    /** **************************************************************************************************** **
     **                                        PRIVATE TEST CONSTANTS                                        **
     ** **************************************************************************************************** **/
     // User for the running the tests
    private static final User FIRST_USER  = utl.Tst.createRunAsUser(utl.Tst.MINIMUM_ACCESS_PROFILE, 'Lightweight_JWT_Bearer_DPoP_Auth_Provider');
    private static final User SECOND_USER = utl.Tst.createRunAsUser(utl.Tst.MINIMUM_ACCESS_PROFILE, 'Lightweight_JWT_Bearer_DPoP_Auth_Provider');

    
    /** **************************************************************************************************** **
     **                                      PRIVATE TEST DATA VARIABLES                                     **
     ** **************************************************************************************************** **/    
    // Variables for holding test data
    private static String                 authProviderName = 'myAuthProvider';
    private static JwtBearerDPoPAuthProvider authProvider;
    private static Map<String,String>     authProviderConfig; 

    /**
     * @description Method to Override the user config and enable "per user" mode
     */
    static void setPerUserConfiguration(){
        // Update Config
        getAuthProviderConfig().put(JwtBearerDPoPAuthProvider.ENABLE_PER_USER_MODE_FIELD_NAME, 'true');
        getAuthProviderConfig().put(JwtBearerDPoPAuthProvider.ENABLE_LOGIN_LOGGING_FIELD_NAME, 'true');
        getAuthProviderConfig().put(JwtBearerDPoPAuthProvider.ENABLE_ERROR_LOGGING_FIELD_NAME, 'true');
        
        // Setup the response from the callable action
        utl.Clbl.setActionResponse('updateMappingLoginDetails', null);
        utl.Clbl.setActionResponse('checkUserMappingExists',    true);
        utl.Clbl.setActionResponse('insertLoginHistoryRecord',  null);
        utl.Clbl.setActionResponse('insertLog',                 null);
    }


    /**
     * @description Method to get auth user data
     */
    static Auth.UserData getAuthUserData(){
        return new Auth.UserData(
            UserInfo.getUserId(),
            UserInfo.getFirstName(),
            UserInfo.getLastName(), 
            UserInfo.getFirstName() + ' ' + UserInfo.getLastName(),
            UserInfo.getUserEmail(),
            'link',             
            UserInfo.getUserName(),
            null,               // Locale
            null,               // Provider
            null,               // Site login
            null                // Attribute map
        );
    }


    /** **************************************************************************************************** **
     **                                             TEST METHODS                                             **
     ** **************************************************************************************************** **/
    /**
     * @description Method to test the initiate function
     */
    @IsTest
    static void testInitiate(){
        
        // Test the method
        Test.startTest();
        PageReference pageReference = getAuthProvider().initiate(getAuthProviderConfig(),'TestState');
        Test.stopTest();
        
        // Assert test results
        Assert.areEqual(
            pageReference.getUrl(),
            URL.getOrgDomainUrl().toExternalForm() + '/services/authcallback/TestAuthProvider?state=TestState',
            'Unexpected callback URL'
        );
    }

    /**
     * @description Method to test the handleCallback() function
     */
    @IsTest
    static void testHandleCallback(){

        // Value to assert
        Auth.AuthProviderTokenResponse tokenResponse;

        // Setup callable action 
        utl.Clbl.setActionResponse('insertLoginHistoryRecord',  null);
        
        // Setup the mock response
        utl.Mck.setResponse(200, JSON.serializePretty(new Map<String,String>{
            'access_token' => 'access_token_value',
            'token_type'   => 'Bearer',
            'expires_in'   => '1682439225'
        }));

        // Run the test
        Test.startTest();
        System.runAs(FIRST_USER){
            tokenResponse = getTokenResponse();
        }
        Test.stopTest();

        // Assert test results
        Assert.areEqual('access_token_value', tokenResponse.oauthToken, 'Unexpected oauthToken value');
        Assert.areEqual('TestState',          tokenResponse.state     , 'Unexpected state value');
    }


    /**
     * @description Method to test the handleCallback() function
     */
    @IsTest
    static void testHandleCallbackAsUser(){

        // Variables to assert
        String fuLoggedInUserId;
        String suLoggedInUserId;

        Auth.AuthProviderTokenResponse fuTokenResponse;
        Auth.AuthProviderTokenResponse suTokenResponse;
        
        // Set per user config
        setPerUserConfiguration();
       
        // Setup the mock response
        utl.Mck.setResponse(200, JSON.serializePretty(new Map<String,String>{
            'access_token' => 'access_token_value',
            'token_type'   => 'Bearer',
            'expires_in'   => '1682439225'
        }));

        // Run the test
        Test.startTest();
        System.runAs(FIRST_USER){
            // Test specific responses
            utl.Clbl.setActionResponse('getSubjectFromUserMapping',       'FIRST_USER');
            utl.Clbl.setActionResponse('getAuthUserDataFromCookieHeader', getAuthUserData());

            // Execute logic
            fuTokenResponse = getTokenResponse();

            // Set the logged in user for checking
            fuLoggedInUserId = getAuthProvider().loggedInUserId;
        }

        System.runAs(SECOND_USER){
            // Test specific responses
            utl.Clbl.setActionResponse('getSubjectFromUserMapping',       'SECOND_USER');
            utl.Clbl.setActionResponse('getAuthUserDataFromCookieHeader', getAuthUserData());

            // Execute logic
            suTokenResponse = getTokenResponse();

            // Set the logged in user for checking
            suLoggedInUserId = getAuthProvider().loggedInUserId;
        }
        Test.stopTest();


        // Assert test results
        Assert.areEqual('access_token_value', fuTokenResponse.oauthToken, 'Unexpected oauthToken value');
        Assert.areEqual('TestState',          fuTokenResponse.state     , 'Unexpected state value');

        // Assert test results
        Assert.areEqual('access_token_value', suTokenResponse.oauthToken, 'Unexpected oauthToken value');
        Assert.areEqual('TestState',          suTokenResponse.state     , 'Unexpected state value');
    }


    /**
     * @description Method to test the refresh() function
     */
    @IsTest
    static void testRefresh(){

         // Setup the mock response
         utl.Mck.setResponse(200, JSON.serializePretty(new Map<String,String>{
            'access_token' => 'access_token_value',
            'token_type'   => 'Bearer',
            'expires_in'   => '1682439225'
        }));
        
        // Setup the response from the callable action 
        utl.Clbl.setActionResponse('insertLoginHistoryRecord', null);

        // Test the method
        Test.startTest();
        Auth.OAuthRefreshResult refreshResult = getAuthProvider().refresh(getAuthProviderConfig(),'[REFRESH_TOKEN]');
        Test.stopTest();

        // Assert test results
        Assert.areEqual('[REFRESH_TOKEN]',      refreshResult.refreshToken, 'Unexpected refreshToken value');
        Assert.areEqual('access_token_value',   refreshResult.accessToken,  'Unexpected accessToken value');
    }


    /**
     * @description Method to test the refresh() function in user mode
     */
    @IsTest
    static void testRefreshAsUser(){

        // Variables to assert
        String fuLoggedInUserId;
        String suLoggedInUserId;

        Auth.OAuthRefreshResult fuRefreshResult;
        Auth.OAuthRefreshResult suRefreshResult;
        
        // Set per user config
        setPerUserConfiguration();

        // Setup the mock response to return a token
        utl.Mck.setResponse(200, JSON.serializePretty(new Map<String,String>{
            'access_token' => 'access_token_value',
            'token_type'   => 'Bearer',
            'expires_in'   => '1682439225'
        }));
 
        // Run the test
        Test.startTest();
        System.runAs(FIRST_USER){
            // Test specific responses
            utl.Clbl.setActionResponse('getSubjectFromUserMapping',       'FIRST_USER');
            utl.Clbl.setActionResponse('getAuthUserDataFromCookieHeader', getAuthUserData());

            // Execute logic
            fuRefreshResult = getAuthProvider().refresh(getAuthProviderConfig(), FIRST_USER.Id);

            // Set the logged in user for checking
            fuLoggedInUserId = getAuthProvider().loggedInUserId;
        }

        System.runAs(SECOND_USER){
            // Test specific responses
            utl.Clbl.setActionResponse('getSubjectFromUserMapping',       'SECOND_USER');
            utl.Clbl.setActionResponse('getAuthUserDataFromCookieHeader', getAuthUserData());

            // Execute logic
            suRefreshResult = getAuthProvider().refresh(getAuthProviderConfig(), SECOND_USER.Id);

            // Set the logged in user for checking
            suLoggedInUserId = getAuthProvider().loggedInUserId;
        }
        Test.stopTest();

        // Assert test results for the first user
        Assert.areEqual(FIRST_USER.Id,        fuLoggedInUserId,             'Unexpected logged in user');
        Assert.areEqual(FIRST_USER.Id,        fuRefreshResult.refreshToken, 'Unexpected refreshToken value');
        Assert.areEqual('access_token_value', fuRefreshResult.accessToken,  'Unexpected accessToken value');

        // Assert test results for the second user
        Assert.areEqual(SECOND_USER.Id,       suLoggedInUserId,             'Unexpected logged in user');
        Assert.areEqual(SECOND_USER.Id,       suRefreshResult.refreshToken, 'Unexpected refreshToken value');
        Assert.areEqual('access_token_value', suRefreshResult.accessToken,  'Unexpected accessToken value');
    }


    /**
     * @description Method to test the getUserInfo() function
     */
    @IsTest
    static void testGetUserInfo(){
        
        // Setup the response from the callable action 
        utl.Clbl.setActionResponse('insertLoginHistoryRecord', null);

        // Setup the mock response
        utl.Mck.setResponse(200, JSON.serializePretty(new Map<String,String>{
            'access_token' => 'access_token_value',
            'token_type'   => 'Bearer',
            'expires_in'   => '1682439225'
        }));

        // Test the method
        Test.startTest();
        Auth.UserData userData = getAuthProvider().getUserInfo(
            getAuthProviderConfig(),
            getTokenResponse()
        );
        Test.stopTest();

        // Assert test results
        Assert.areEqual(UserInfo.getUserEmail(),  userData.email, 'Unexpected email value');
    }


    /**
     * @description Method to test the getCustomMetadataType() function
     */
    @IsTest
    static void testGetCustomMetadataType(){
        // Assert test results
        Assert.areEqual(
            String.valueOf(JwtBearerDPoPAuthProvider__mdt.getSObjectType()),
            getAuthProvider().getCustomMetadataType(),
            'Unexpected custom metadata value'
        );
    }


    /**
     * @description Method to test the exceptions thrown in case there is no package installed
     */
    @IsTest
    static void testHandleException(){
    
        // Override the user config and enable error logging to "test" the callable methods
        getAuthProviderConfig().put(JwtBearerDPoPAuthProvider.ENABLE_ERROR_LOGGING_FIELD_NAME, 'true');
 
        // Setup the response from the callable action 
        utl.Clbl.setActionResponse('insertLog', null);
        utl.Clbl.setActionResponse('insertLoginHistoryRecord', null);

        // The provider now includes the original stack trace in its diagnostic message.
        JwtBearerDPoPAuthProvider.GenericException sourceException = new JwtBearerDPoPAuthProvider.GenericException('Message');
        try{
            JwtBearerDPoPAuthProvider sap = new JwtBearerDPoPAuthProvider();
            // Try to handle the exception
            sap.handleException(
                sourceException,
                getAuthProviderConfig()
            );

            // This method will fail the test as it should not be reached
            utl.Tst.assertExceptionHasBeenThrow();

        }catch(Exception e){
            
            // Assert the exception works as expected
            utl.Tst.assertExceptionMessage(
                JwtBearerDPoPAuthProvider.GENERIC_EXCEPTION_MSG,
                String.valueOf(JwtBearerDPoPAuthProvider.GenericException.class),
                sourceException.getMessage() + sourceException.getStackTraceString(),
                e
            ); 
        }
        
    }


    @IsTest
    static void testDPoPNonceRetry(){
        NonceProvider provider = new NonceProvider();
        Map<String,String> config = getDPoPConfig();
        Auth.OAuthRefreshResult result = provider.refresh(config, 'user-id');
        Assert.areEqual('dpop-access-token', result.accessToken);
        Assert.areEqual('user-id', result.refreshToken);
        Assert.areEqual(2, provider.requests);
        Assert.areEqual(1, provider.noncePublications);
        Assert.areEqual(null, provider.nonces[0]);
        Assert.areEqual('server-nonce', provider.nonces[1]);
        Assert.areNotEqual(provider.assertions[0], provider.assertions[1], 'Retry needs a fresh assertion');
    }

    @IsTest
    static void testDPoPCallback(){
        NonceProvider provider = new NonceProvider();
        Auth.AuthProviderTokenResponse result = provider.handleCallback(getDPoPConfig(),
            new Auth.AuthProviderCallbackState(null, null, new Map<String,String>{'state' => 'state'}));
        Assert.areEqual('dpop-access-token', result.oauthToken);
        Assert.areEqual('state', result.state);
        Assert.areEqual(2, provider.requests);
    }

    @IsTest
    static void testDPoPErrors(){
        for(String mode : new List<String>{'missing-nonce', 'repeat', 'bearer', 'oauth-error'}){
            NonceProvider provider = new NonceProvider();
            provider.mode = mode;
            try{
                provider.refresh(getDPoPConfig(), 'user-id');
                Assert.fail('Expected failure for ' + mode);
            }catch(JwtBearerDPoPAuthProvider.GenericException e){
                String expected = mode == 'missing-nonce' ? 'omitted the DPoP-Nonce header' :
                    mode == 'repeat' ? 'repeated the DPoP nonce challenge' :
                    mode == 'bearer' ? 'Expected a successful DPoP-bound token response' : 'invalid_grant';
                Assert.isTrue(e.getMessage().contains(expected), e.getMessage());
            }
            Assert.areEqual(mode == 'repeat' || mode == 'bearer' ? 2 : 1, provider.requests);
        }
    }

    @IsTest
    static void testDPoPRequiresCertificate(){
        NonceProvider provider = new NonceProvider();
        Map<String,String> config = getDPoPConfig();
        config.put(JwtBearerDPoPAuthProvider.DPOP_CERT_FIELD_NAME, ' ');
        try{
            provider.refresh(config, 'user-id');
            Assert.fail('Expected missing certificate error');
        }catch(JwtBearerDPoPAuthProvider.GenericException e){
            Assert.isTrue(e.getMessage().contains('DPoP Certificate Name is required'));
        }
        Assert.areEqual(0, provider.requests);
    }

    /** A generic DPoP server need not issue a nonce at all. */
    @IsTest
    private static void tokenWithoutNonce(){
        NonceProvider provider = new NonceProvider();
        provider.mode = 'no-nonce';
        Auth.OAuthRefreshResult result = provider.refresh(getDPoPConfig(), UserInfo.getUserId());
        Assert.areEqual('dpop-access-token', result.accessToken);
        Assert.areEqual(1, provider.requests);
        Assert.areEqual(0, provider.noncePublications);
    }

    /** Verify generic claims and nonce keys without contacting an authorization server. */
    @IsTest
    private static void explicitJwtConfiguration(){
        Map<String,String> config = getDPoPConfig();
        String assertion = new JwtBearerDPoPAuthProvider().generateJWS(config);
        Map<String,Object> claims = (Map<String,Object>) JSON.deserializeUntyped(
            oauth.DPoPEncoding.decode(assertion.split('\\.')[1]).toString());
        Assert.areEqual('urn:example:jwt-audience', claims.get('aud'));
        Assert.areEqual('[ISSUER]', claims.get('iss'));
        Assert.areEqual('[SUBJECT]', claims.get('sub'));
        Assert.areEqual('https://identity.example.com', JwtBearerDPoPAuthProvider.getAuthorizationServerOrigin(config));
        Assert.areEqual(300, JwtBearerDPoPAuthProvider.getNonceTtlSeconds(config));
        String ttlField = String.valueOf(JwtBearerDPoPAuthProvider__mdt.DPoP_Nonce_TTL_Seconds__c);
        config.put(ttlField, '82800');
        Assert.areEqual(82800, JwtBearerDPoPAuthProvider.getNonceTtlSeconds(config));
        for(String invalidTtl : new List<String>{'0', '86401', '1.5'}){
            config.put(ttlField, invalidTtl);
            try{
                JwtBearerDPoPAuthProvider.getNonceTtlSeconds(config);
                Assert.fail('Invalid nonce retention must be rejected.');
            }catch(JwtBearerDPoPAuthProvider.TokenException expected){
                Assert.isTrue(expected.getMessage().contains('Nonce TTL Seconds'));
            }
        }
    }

    /** Reject incomplete generic configuration before any token request is sent. */
    @IsTest
    private static void invalidJwtConfiguration(){
        for(String fieldName : new List<String>{
            JwtBearerDPoPAuthProvider.TOKEN_ENDPOINT_FIELD_NAME,
            JwtBearerDPoPAuthProvider.JWT_AUDIENCE_FIELD_NAME,
            JwtBearerDPoPAuthProvider.JWT_ISSUER_FIELD_NAME,
            JwtBearerDPoPAuthProvider.JWT_SUBJECT_FIELD_NAME
        }){
            Map<String,String> config = getDPoPConfig();
            config.put(fieldName, ' ');
            NonceProvider provider = new NonceProvider();
            try{
                provider.refresh(config, 'user-id');
                Assert.fail('Missing JWT configuration must fail.');
            }catch(JwtBearerDPoPAuthProvider.GenericException expected){
                Assert.isTrue(expected.getMessage().contains('required') ||
                    expected.getMessage().contains('absolute HTTPS URL'));
            }
            Assert.areEqual(0, provider.requests);
        }
    }

    private static Map<String,String> getDPoPConfig(){
        Map<String,String> config = getAuthProviderConfig().clone();
        config.put(JwtBearerDPoPAuthProvider.ENABLE_DPOP_FIELD_NAME, 'true');
        config.put(JwtBearerDPoPAuthProvider.DPOP_CERT_FIELD_NAME, ' dpopCert ');
        config.put(JwtBearerDPoPAuthProvider.TOKEN_ENDPOINT_FIELD_NAME, 'https://identity.example.com/custom/token/?tenant=example');
        config.put(JwtBearerDPoPAuthProvider.ENABLE_LOGIN_HISTORY_FIELD_NAME, 'false');
        return config;
    }

    private class NonceProvider extends JwtBearerDPoPAuthProvider{
        Integer requests = 0;
        Integer noncePublications = 0;
        String mode = 'success';
        List<String> nonces = new List<String>();
        List<String> assertions = new List<String>();

        protected override void publishTokenNonce(Map<String,String> configuration, String nonce, Datetime obtainedAt, String proof){
            Assert.areEqual('server-nonce', nonce);
            Assert.isNotNull(obtainedAt);
            Assert.areEqual('proof-2', proof);
            noncePublications++;
        }

        protected override String generateTokenProof(String endpoint, String certificateName, String nonce){
            Assert.areEqual('https://identity.example.com/custom/token/?tenant=example', endpoint);
            Assert.areEqual('dpopCert', certificateName);
            nonces.add(nonce);
            return 'proof-' + nonces.size();
        }

        protected override void executeTokenCallout(utl.Rst callout){
            requests++;
            callout.setupRequest();
            Assert.areEqual('https://identity.example.com/custom/token/?tenant=example', callout.getRequest().getEndpoint());
            Assert.areEqual('POST', callout.getRequest().getMethod());
            Assert.areEqual('proof-' + requests, callout.getRequest().getHeader('DPoP'));
            String body = callout.getRequest().getBody();
            Assert.isTrue(body.contains('assertion='));
            Assert.isTrue(body.contains('jwt-bearer'));
            assertions.add(body);
            if(mode == 'oauth-error'){
                utl.Mck.setResponse(400, '{"error":"invalid_grant"}');
            }else if(mode == 'no-nonce'){
                utl.Mck.setResponse(200, '{"access_token":"dpop-access-token","token_type":"DPoP"}');
            }else if(requests == 1 || mode == 'repeat'){
                Map<String,String> headers = new Map<String,String>();
                if(mode != 'missing-nonce'){
                    headers.put('DPoP-Nonce', 'server-nonce');
                }
                utl.Mck.setResponse(400, '{"error":"use_dpop_nonce"}', headers);
            }else{
                utl.Mck.setResponse(200, JSON.serialize(new Map<String,String>{
                    'access_token' => 'dpop-access-token',
                    'token_type' => mode == 'bearer' ? 'Bearer' : 'DPoP'
                }));
            }
            callout.call();
        }
    }

    /** **************************************************************************************************** **
     **                                      PRIVATE TEST DATA METHODS                                       **
     ** **************************************************************************************************** **/
    /**
     * @description Method that return a mock token response
     * @return      Mock token reponse
     */
    private static Auth.AuthProviderTokenResponse getTokenResponse(){
        return getAuthProvider().handleCallback(
            getAuthProviderConfig(),
            new Auth.AuthProviderCallbackState(
                null,
                null,
                new Map<String,String>{
                    'code' => 'NoCodeRequiredButMandatory',
                    'state'=> 'TestState'
                }
            )
        );
    }


    /**
     * @description Method to create a Auth Provider (JwtBearerDPoPAuthProvider) class instance that is
     *              used for testing
     * @return      Class representing the Auth Provider
     */
    private static JwtBearerDPoPAuthProvider getAuthProvider(){
        if(authProvider == null){
            authProvider = new JwtBearerDPoPAuthProvider();
        }
        return authProvider;
    }


    /**
     * @description Method to generate the Auth Provider Config data that is used for testing
     * @return      The auth provider configuration data map
     */
    private static Map<String,String> getAuthProviderConfig(){
        if(authProviderConfig == null){
            authProviderConfig=  new Map<String,String>{
                JwtBearerDPoPAuthProvider.TOKEN_ENDPOINT_FIELD_NAME            => 'https://localhost/oauth/token',
                JwtBearerDPoPAuthProvider.JWT_AUDIENCE_FIELD_NAME           => 'urn:example:jwt-audience',
                JwtBearerDPoPAuthProvider.JWT_SUBJECT_FIELD_NAME       => '[SUBJECT]',
                JwtBearerDPoPAuthProvider.JWT_ISSUER_FIELD_NAME     => '[ISSUER]',
                JwtBearerDPoPAuthProvider.AUTH_PROVIDER_NAME_FIELD_NAME   => 'TestAuthProvider',
                JwtBearerDPoPAuthProvider.JWS_SIGNING_CERT_FIELD_NAME     => 'certName',
                JwtBearerDPoPAuthProvider.ENABLE_PER_USER_MODE_FIELD_NAME => 'false',
                JwtBearerDPoPAuthProvider.ENABLE_ERROR_LOGGING_FIELD_NAME => 'false',
                JwtBearerDPoPAuthProvider.ENABLE_LOGIN_LOGGING_FIELD_NAME => 'false',
                JwtBearerDPoPAuthProvider.ENABLE_LOGIN_HISTORY_FIELD_NAME => 'true'
            };
        }
        return authProviderConfig;
    }
}
