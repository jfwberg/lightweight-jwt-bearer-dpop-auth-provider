/**
 * @author      Justus van den Berg (jfwberg@gmail.com)
 * @date        October 2023
 * @copyright   (c) 2023 Justus van den Berg
 * @license     MIT (See LICENSE file in the project root)
 * @description A generic JWT Bearer Auth Provider for Named Credentials with optional DPoP
 * @note        In order to use the (error) logging functions and to enabled "Per User" mode for
 *              user context mappings, It is required that the "Lightweight - Auth Provider Util
 *              v2" package is installed.
 */
@SuppressWarnings('PMD.CyclomaticComplexity')
global virtual with sharing class JwtBearerDPoPAuthProvider extends Auth.AuthProviderPluginClass{
    // Subscriber orgs must be able to instantiate the managed authentication plugin.
    global JwtBearerDPoPAuthProvider(){}

    
    /** **************************************************************************************************** **
     **                                          PRIVATE VARIABLES                                           **
     ** **************************************************************************************************** **/
    // For debugging purposes extract the callout data
    private utl.Rst tokenCallout;

    // The optional auth provider util for error logging and per user principal (requires the "Lightweight - Auth Provider Util v2" package)
    // If you dont want this depencency, disable the options "Enable Error Logging", "Enabled Per user principal" and "Enabled Per User Login Logging" in the Custom Auth Provider Setup.
    private  Callable authProviderUtil;

    // The details of the logged in user
    @TestVisible private String        loggedInUserId   = UserInfo.getUserId();
    @TestVisible private Auth.UserData loggedInUserData = new Auth.UserData(
         UserInfo.getUserId(),    // User Id
         UserInfo.getFirstName(), // First Name
         UserInfo.getLastName(),  // Last Name
         UserInfo.getFirstName() + ' ' +  UserInfo.getLastName(), // Full Name (user name here)
         UserInfo.getUserEmail(), // Email Address
         null,                    // Link
         UserInfo.getUserName(),  // Username
         UserInfo.getLocale(),    // Locale
         null,                    // Provider
         null,                    // Site login
         null                     // Attribute map
    );

    
    /** **************************************************************************************************** **
     **                                          PRIVATE CONSTANTS                                           **
     ** **************************************************************************************************** **/
    // Grant details
    @TestVisible private final static String TOKEN_ENDPOINT_FIELD_NAME  = String.valueOf(JwtBearerDPoPAuthProvider__mdt.Token_Endpoint_URL__c);
    @TestVisible private final static String JWT_AUDIENCE_FIELD_NAME = String.valueOf(JwtBearerDPoPAuthProvider__mdt.JWT_Audience__c);
    
    // JWT Settings
    @TestVisible private final static String JWT_SUBJECT_FIELD_NAME  = String.valueOf(JwtBearerDPoPAuthProvider__mdt.JWT_Subject__c);
    @TestVisible private final static String JWT_ISSUER_FIELD_NAME= String.valueOf(JwtBearerDPoPAuthProvider__mdt.JWT_Issuer__c);
    
    
    // Specify the name for your auth provider for the callback URL
    @TestVisible private final static String AUTH_PROVIDER_NAME_FIELD_NAME    = String.valueOf(JwtBearerDPoPAuthProvider__mdt.Auth_Provider_Name__c);

    // The API name of the certificate and the algorithm used for signing the JWT
    @TestVisible private final static String JWS_SIGNING_CERT_FIELD_NAME      = String.valueOf(JwtBearerDPoPAuthProvider__mdt.JWT_Signing_Certificate_Name__c);
    @TestVisible private final static String ENABLE_DPOP_FIELD_NAME = String.valueOf(JwtBearerDPoPAuthProvider__mdt.Enable_DPoP__c);
    @TestVisible private final static String DPOP_CERT_FIELD_NAME = String.valueOf(JwtBearerDPoPAuthProvider__mdt.DPoP_Certificate_Name__c);
    
    // Setup switches
    @TestVisible private final static String ENABLE_PER_USER_MODE_FIELD_NAME = String.valueOf(JwtBearerDPoPAuthProvider__mdt.Enable_Per_User_Mode__c);
    @TestVisible private final static String ENABLE_ERROR_LOGGING_FIELD_NAME = String.valueOf(JwtBearerDPoPAuthProvider__mdt.Enable_Error_Logging__c);
    @TestVisible private final static String ENABLE_LOGIN_LOGGING_FIELD_NAME = String.valueOf(JwtBearerDPoPAuthProvider__mdt.Enable_Per_User_Login_Logging__c);
    @TestVisible private final static String ENABLE_LOGIN_HISTORY_FIELD_NAME = String.valueOf(JwtBearerDPoPAuthProvider__mdt.Enable_Login_History__c);

    // This will generate the GUID that is used to identify this specific transaction so it can be followed through the logs
    @TestVisible private final static String GUID = utl.Rst.guid();

    // Parameter names
    @TestVisible private final static String PARAM_NAME_STATE = 'state';

    // Test Cookie header
    @TestVisible private final static String TEST_COOKIE_HEADER = 'sid=[SESSION_ID];';
    
    // Any messages go here
    @TestVisible private final static String GENERIC_EXCEPTION_MSG      = 'A {0} was thrown with the message: {1}';
    @TestVisible private final static String NO_USER_MAPPING_MSG        = 'Nu User Mapping Record was found for Auth Proivder "{0}" with user "{1}"';    
    @TestVisible private final static String MISSING_UTIL_PACKAGE_MSG   = 'Issue whilst instantiating the AuthProviderUtil class. Make sure the "Lightweight - Auth Provider Util v2" package is installed. Alternatively, DISABLE the options "Enable Error Logging", "Enable Per user principal" and "Enable Per User Login Logging" in the Custom Auth Provider Setup.';
    @TestVisible private final static String INVALID_TOKEN_RESPONSE_MSG = 'Unexpected response when calling the token endpoint: {0}';
    

    /** **************************************************************************************************** **
     **                                       PUBLIC INTERFACE METHODS                                       **
     ** **************************************************************************************************** **/
    /**
     * @description     Returns the URL where the user is redirected for authentication.
     * @param           authProviderConfiguration The configuration items for the custom authentication
     *                                            provider that have been configured in the custom
     *                                            metadata type.
     * @param           stateToPropagate          The state passed in to initiate the authentication
     *                                            request for the user
     * @return          The URL of the page where the user is redirected for authentication.
     * @false-positives The URL is generated at a known source and no danger. It's not user updateable.
     *                  Also the remote site settings will prevent any unauthorised endpoint call-outs
     */
    @SuppressWarnings('PMD.ApexOpenRedirect')
    global PageReference initiate(Map<String,String> authProviderConfiguration, String stateToPropagate){ 

        // Get the standard auth provider endpoint url
        PageReference pageReference = this.getCallbackURL(authProviderConfiguration);
        
        // Add the state parameter
        pageReference.getParameters().put(PARAM_NAME_STATE, stateToPropagate);

        // Return the pageReference
        return pageReference;
    }


    /**
     * @description Uses the authentication providerâ€™s supported authentication protocol to return an
     *              OAuth access token, OAuth secret or refresh token, and the state passed in when the
     *              request for the current user was initiated.
     * @param       authProviderConfiguration The configuration items for the custom authentication
     *                                        provider that have been configured in the custom metadata
     *                                        type.
     * @param       callbackState             The class that contains the HTTP headers, body, and
     *                                        queryParams of the authentication request.
     * @return      Creates an instance of the AuthProviderTokenResponse class
     * @note        There is no refresh token in the OAUth 2.0 JWT Client Authentication flow so we
     *              just ignore this value or put in a random, invalid value.
     */
    global Auth.AuthProviderTokenResponse handleCallback(Map<String,String> authProviderConfiguration, Auth.AuthProviderCallbackState callbackState){
        try{
            // Check if the "per user" principal is enabled and if so set the logged in user Id
            if(Boolean.valueOf(authProviderConfiguration.get(ENABLE_PER_USER_MODE_FIELD_NAME))){
                this.setLoggedInUserDetails(callbackState);
            }

            // Retrieve a new token from the token endpoint
            TokenResponse tokenResponse = this.retrieveToken(authProviderConfiguration);

            // Manage the login history
            this.handleInsertHistoryRecord(
                authProviderConfiguration,
                'Initial',
                String.isNotBlank(tokenResponse.access_token),
                'JWT Bearer',
                this.tokenCallout
            );

            // Check if the per user principal is enabled, if so update the log entry for that user mapping
            if( Boolean.valueOf(authProviderConfiguration.get(ENABLE_PER_USER_MODE_FIELD_NAME)) &&
                Boolean.valueOf(authProviderConfiguration.get(ENABLE_LOGIN_LOGGING_FIELD_NAME))){
                
                // Update the mapping record    
                getAuthProviderUtil().call('updateMappingLoginDetails', new Map<String, Object> { 
                    'authProviderName' => authProviderConfiguration.get(AUTH_PROVIDER_NAME_FIELD_NAME)?.trim(),
                    'userId'           => loggedInUserId
                });
            }

            // Error with the token, purposely thrown here to manage proper error logging
            if(String.isBlank(tokenResponse.access_token)){
                throw new TokenException(String.format(INVALID_TOKEN_RESPONSE_MSG, new String[]{tokenCallout.getResponse().getBody()}));
            }
           
            // In the per user authorization we need to abuse the user id as refresh token so that
            // a new token can be retrieved in the correct user context
            return new Auth.AuthProviderTokenResponse(
                authProviderConfiguration.get(AUTH_PROVIDER_NAME_FIELD_NAME)?.trim(),
                tokenResponse.access_token,
                loggedInUserId,
                callbackState.queryParameters.get(PARAM_NAME_STATE)
            ); 
        }catch(Exception e){
            handleException(e, authProviderConfiguration);
        }

        // Unreachable statement to please the apex compiler
        return null;
    }


    /**
     * @description Returns a new access token, which is used to update an expired access token.
     * @param       authProviderConfiguration The configuration items for the custom authentication
     *                                        provider that have been configured in the custom metadata
     *                                        type.
     * @param       refreshToken              The userId for per user configuration or null for named principal
     * @return      Returns the new access token, or an error message if an error occurs.
     * @note        There is no refresh token in the JWT Bearer grant, so I am going to abuse the refreshToken
     *              param to store the matching user Id
     */
    global override Auth.OAuthRefreshResult refresh(Map<String,String> authProviderConfiguration, String refreshToken){
        try{
            // Check if the "per user" principal is enabled and if so set the logged in user Id
            // This way the correct user is
            if(Boolean.valueOf(authProviderConfiguration.get(ENABLE_PER_USER_MODE_FIELD_NAME))){
                loggedInUserId = refreshToken;
            }

            // Retrieve a new token from the token endpoint
            TokenResponse tokenResponse = this.retrieveToken(authProviderConfiguration);

            // Manage the login history
            this.handleInsertHistoryRecord(
                authProviderConfiguration,
                'Refresh',
                String.isNotBlank(tokenResponse.access_token),
                'JWT Bearer',
                this.tokenCallout
            );
            
            // Check if the per user principal is enabled, if so update the log entry for that user mapping
            if( Boolean.valueOf(authProviderConfiguration.get(ENABLE_PER_USER_MODE_FIELD_NAME)) &&
                Boolean.valueOf(authProviderConfiguration.get(ENABLE_LOGIN_LOGGING_FIELD_NAME))){
                
                // Update the mapping record    
                getAuthProviderUtil().call('updateMappingLoginDetails', new Map<String, Object> { 
                    'authProviderName' => authProviderConfiguration.get(AUTH_PROVIDER_NAME_FIELD_NAME)?.trim(),
                    'userId'           => loggedInUserId
                });
            }

            // Error with the token, purposely thrown here to manage proper error logging
            if(String.isBlank(tokenResponse.access_token)){
                throw new TokenException(String.format(INVALID_TOKEN_RESPONSE_MSG, new String[]{this.tokenCallout.getResponse().getBody()}));
            }

            // Create a new refresh token
            return new Auth.OAuthRefreshResult(
                tokenResponse.access_token,
                refreshToken
            );

        }catch(Exception e){
            handleException(e, authProviderConfiguration);
        }

        // Unreachable statement to please the apex compiler
        return null;
    }


    /**
     * @description Returns information from the custom authentication provider about the current user.
     *              This information is used by the registration handler and in other authentication
     *              provider flows.
     * @param       authProviderConfiguration The configuration items for the custom authentication
     *                                        provider that have been configured in the custom metadata
     *                                        type.
     * @param       response                  The OAuth access token, OAuth secret or refresh token,
     *                                        and state provided by the authentication provider to
     *                                        authenticate the current user.
     * @return      Creates a new instance of the Auth.UserData class.
     * @note        User data is not being used in the OAUth 2.0 JWT Client Authentication flow as it
     *              is a system to system integration. As some basic required info I put in an
     *              integration user.
     */
    global Auth.UserData getUserInfo(Map<string,string> authProviderConfiguration, Auth.AuthProviderTokenResponse response) {
        return this.loggedInUserData;
    }


    /**
     * @description Returns the custom metadata type API name for a custom OAuth-based authentication
     *              provider for single sign-on to Salesforce.
     * @return      The custom metadata type API name for the authentication provider.
     */
    global String getCustomMetadataType() {
        return String.valueOf(JwtBearerDPoPAuthProvider__mdt.getSObjectType());
    }


    /** **************************************************************************************************** **
     **                                       PRIVATE SUPPORT METHODS                                        **
     ** **************************************************************************************************** **/
    /**
     * @description     Method to Generate the standard Salesforce Auth Provider callback URL for the
     *                  specific Auth Provider Name.
     * @param           authProviderConfiguration The configuration items for the custom authentication
     *                                            provider that have been configured in the custom
     *                                            metadata type.
     * @return          The Auth Provider's callback URL
     * @false-positives The URL is generated at a known source and no danger. It's not user updateable.
     *                  Also the remote site settings will prevent any unauthorised endpoint call-outs
     */
    @SuppressWarnings('PMD.ApexOpenRedirect')
    private PageReference getCallbackURL(Map<String,String> authProviderConfiguration){
        
        // By default generate the Standard Salesforce Callback URL for the Auth Provider
        return new PageReference(
            URL.getOrgDomainUrl().toExternalForm() + '/services/authcallback/' + authProviderConfiguration.get(AUTH_PROVIDER_NAME_FIELD_NAME)?.trim()
        );
    }


    /**
     * @description Method to parse the token response JSON into a TokenResponse Object
     * @param       tokenResponseJSON The JSON response returned from the Authorisation Server
     * @return      A TokenResponse Object
     */
    private TokenResponse parseTokenResponse(String tokenResponseJSON){
        return (TokenResponse) JSON.deserialize(tokenResponseJSON, TokenResponse.class);
    }


    /**
     * @description Method that generates the JWT, JWS and HTTP Request to retrieve an access token
     *              from the configured token endpoint.
     * @param       authProviderConfiguration The configuration items for the custom authentication
     *                                        provider that have been configured in the custom metadata
     *                                        type.
     * @return      A TokenResponse with the access token
     * @throws      TokenException            There is an error in parsing the token response
     */
    private TokenResponse retrieveToken(Map<String,String> authProviderConfiguration){
        Boolean enableDPoP = 'true'.equalsIgnoreCase(authProviderConfiguration.get(ENABLE_DPOP_FIELD_NAME));
        String certificateName = authProviderConfiguration.get(DPOP_CERT_FIELD_NAME)?.trim();
        if(enableDPoP && String.isBlank(certificateName)){
            throw new TokenException('DPoP Certificate Name is required when Enable DPoP is selected.');
        }
        String endpoint = authProviderConfiguration.get(TOKEN_ENDPOINT_FIELD_NAME)?.trim();
        // Preserve the full endpoint, including its path, trailing slash and query.
        if(String.isBlank(endpoint) || !endpoint.startsWith('https://') || String.isBlank(new Url(endpoint).getHost())){
            throw new TokenException('Token Endpoint URL must be an absolute HTTPS URL.');
        }
        if(String.isBlank(authProviderConfiguration.get(JWT_AUDIENCE_FIELD_NAME)) ||
           String.isBlank(authProviderConfiguration.get(JWT_ISSUER_FIELD_NAME))){
            throw new TokenException('JWT Audience and JWT Issuer are required.');
        }
        if(enableDPoP){ getNonceTtlSeconds(authProviderConfiguration); }
        String nonce;
        Datetime nonceObtainedAt;
        for(Integer attempt = 0; attempt < 2; attempt++){
            this.tokenCallout = new utl.Rst()
                .setEndpoint(endpoint)
                .setHandleSfResponse(false)
                .setContentTypeHeaderToFormUrlEncoded(new Map<String,String>{
                    'grant_type' => 'urn:ietf:params:oauth:grant-type:jwt-bearer',
                    'assertion' => this.generateJWS(authProviderConfiguration)
                });
            String proof;
            if(enableDPoP){
                proof = generateTokenProof(endpoint, certificateName, nonce);
                this.tokenCallout.setHeader('DPoP', proof);
            }
            executeTokenCallout(this.tokenCallout);
            HttpResponse response = this.tokenCallout.getResponse();
            TokenResponse tokenResponse = this.parseTokenResponse(response.getBody());
            if(enableDPoP && oauth.DPoPResponse.isNonceChallenge(response)){
                nonce = oauth.DPoPResponse.nonce(response);
                nonceObtainedAt = System.now();
                if(String.isBlank(nonce)){
                    throw new TokenException('Token endpoint requested a DPoP nonce but omitted the DPoP-Nonce header.');
                }
                if(attempt == 1){
                    throw new TokenException('Token endpoint repeated the DPoP nonce challenge after retry.');
                }
                continue;
            }
            if(enableDPoP && String.isNotBlank(tokenResponse.access_token)){
                if(response.getStatusCode() != 200 || !'DPoP'.equalsIgnoreCase(tokenResponse.token_type)){
                    throw new TokenException('Expected a successful DPoP-bound token response.');
                }
                // Publish only after the authorization server accepted this proof and bound the token.
                // A success response can rotate the nonce; otherwise retain the challenge value.
                if(String.isNotBlank(oauth.DPoPResponse.nonce(response))){
                    nonce = oauth.DPoPResponse.nonce(response);
                    nonceObtainedAt = System.now();
                }
                // Nonces are optional in DPoP; publish only when supplied by the server.
                if(String.isNotBlank(nonce)){
                    publishTokenNonce(authProviderConfiguration, nonce, nonceObtainedAt, proof);
                }
            }
            return tokenResponse;
        }
        throw new TokenException('Unable to complete the DPoP token exchange.');
    }

    /** Return the authorization-server origin used by nonce-store context keys. */
    @TestVisible
    private static String getAuthorizationServerOrigin(Map<String,String> configuration){
        Url endpoint = new Url(configuration.get(TOKEN_ENDPOINT_FIELD_NAME)?.trim());
        Integer port = endpoint.getPort();
        return endpoint.getProtocol() + '://' + endpoint.getHost() +
            ((port != -1 && port != 443) ? ':' + port : '');
    }

    /** Bound local nonce retention to the standalone store's maximum lifetime. */
    @TestVisible
    private static Integer getNonceTtlSeconds(Map<String,String> configuration){
        String value = configuration.get(String.valueOf(JwtBearerDPoPAuthProvider__mdt.DPoP_Nonce_TTL_Seconds__c));
        Decimal seconds = String.isBlank(value) ? 300 : Decimal.valueOf(value);
        if(seconds < 1 || seconds > 86400 || seconds != seconds.setScale(0)){
            throw new TokenException('DPoP Nonce TTL Seconds must be an integer from 1 to 86400.');
        }
        return seconds.intValue();
    }

    // Virtual boundaries let tests exercise retries without a real signing certificate.
    protected virtual String generateTokenProof(String endpoint, String certificateName, String nonce){
        return oauth.DPoPProof.token('POST', endpoint, certificateName, nonce);
    }

    protected virtual void executeTokenCallout(utl.Rst callout){
        callout.call();
    }

    /**
     * @description Store token-endpoint state for the resource library, without resource callouts.
     *              This integration uses the standalone oauth managed package;
     *              resource execution remains the responsibility of the calling library.
     */
    protected virtual void publishTokenNonce(Map<String,String> configuration, String nonce, Datetime obtainedAt, String proof){
        oauth.NonceContext context = oauth.NonceStore.createContext(
            'jwt-bearer-dpop', configuration.get(AUTH_PROVIDER_NAME_FIELD_NAME)?.trim(),
            configuration.get(JWT_ISSUER_FIELD_NAME)?.trim(),
            getAuthorizationServerOrigin(configuration), oauth.DPoPKey.thumbprintFromProof(proof)
        );
        // Retention is a configurable local policy. This is not
        // a server-issued expiry timestamp; callers must still recover on rejection.
        if('true'.equalsIgnoreCase(configuration.get(ENABLE_PER_USER_MODE_FIELD_NAME))){
            oauth.NonceStore.writeForUser(loggedInUserId, context, nonce, obtainedAt, obtainedAt.addSeconds(getNonceTtlSeconds(configuration)));
        }else{
            oauth.NonceStore.writeShared(context, nonce, obtainedAt, obtainedAt.addSeconds(getNonceTtlSeconds(configuration)));
        }
    }


    /**
     * @description Method to generate a JWT and JWS Compact Serialization
     *              The configured issuer, audience and subject are used verbatim after trimming.
     *              Assertions use the Salesforce-stored signing certificate with RS256.
     * @param       authProviderConfiguration The configuration items for the custom authentication
     *                                        provider that have been configured in the custom metadata
     *                                        type.
     * @return      JWS Compact Serialized, generated from the configuration
     */
    @TestVisible
    private String generateJWS(Map<String,String> authProviderConfiguration){
        
        // Create the JWK header
        String header = JSON.serialize(new Map<String,String>{
            'alg' => 'RS256',
            'typ' => 'JWT'
        });

        String subject = getSubject(authProviderConfiguration);
        if(String.isBlank(subject)){
            throw new SubjectException('JWT Subject is required for the selected principal.');
        }

        // Create the JWT payload
        String payload = JSON.serialize(new Map<String,Object>{
            'iss' => authProviderConfiguration.get(JWT_ISSUER_FIELD_NAME)?.trim(),
            'aud' => getAudience(authProviderConfiguration),
            'sub' => subject,
            'exp' => (DateTime.now().addSeconds(300).getTime() / 1000),
            'jti' => utl.Rst.guid()
        });        
        
        // Encode and combine the header and body for signing
        String b64UrlEncodedHeaderAndPayload = String.format('{0}.{1}',
            new String[]{
                oauth.DPoPEncoding.encode(Blob.valueOf(header )),
                oauth.DPoPEncoding.encode(Blob.valueOf(payload))
            }
        );

        // Generate the signature
        String b64UrlEncodedSignature = (!Test.isRunningTest()) ? oauth.DPoPEncoding.encode(
            Crypto.signWithCertificate(
                'RSA-SHA256',
                Blob.valueOf(b64UrlEncodedHeaderAndPayload),
                authProviderConfiguration.get(JWS_SIGNING_CERT_FIELD_NAME)?.trim()
            )
        ) : '[TEST_CLASS_VALUE_BECAUSE_THERE_IS_NO_MOCK_CERT_OPTION]';

        // Create and return the JWT in a signed and compact serialization
        return String.format('{0}.{1}', new String[]{
            b64UrlEncodedHeaderAndPayload,
            b64UrlEncodedSignature
        });
    }


    /** **************************************************************************************************** **
     **                                       PRIVATE UTILITY METHODS                                        **
     ** **************************************************************************************************** **/
    /**
     * @description Returns the explicitly configured JWT audience
     * @param       authProviderConfiguration The configuration items for the custom authentication
     *                                        provider that have been configured in the custom metadata
     *                                        type.
     * @return      The audience accepted by the authorization server
     */
    private static String getAudience(Map<String,String> authProviderConfiguration){
        return authProviderConfiguration.get(JWT_AUDIENCE_FIELD_NAME)?.trim();
    }


    /**
     * @description Method that logs an exception and transforms any exception type into a
     *              GenericException
     * @param       e                         The exception that is thrown and needs to be handled
     * @param       authProviderConfiguration The configuration items for the custom authentication
     *                                        provider that have been configured in the custom metadata
     *                                        type.
     * @throws      GenericException          Always
     */
    @TestVisible
    private void handleException(Exception e, Map<String,String> authProviderConfiguration){
        
        // Generate a generic exception message for the error handling and to be thrown to the user
        String exceptionMessage = String.format(GENERIC_EXCEPTION_MSG, new String[]{e.getTypeName(), e.getMessage() + e.getStackTraceString()});
        
        // If logging is enabled use the "Lightweight - Auth Provider Util v2" method to insert an error log
        // This does mean a dependency with a different package, simply remove this code if you don't
        // want to install the dependency      
        if(Boolean.valueOf(authProviderConfiguration.get(ENABLE_ERROR_LOGGING_FIELD_NAME))){
            
            getAuthProviderUtil().call('insertLog', new Map<String, Object> { 
                'authProviderName' => authProviderConfiguration.get(AUTH_PROVIDER_NAME_FIELD_NAME)?.trim(),
                'userId'           => this.loggedInUserId,
                'logId'            => GUID,
                'message'          => exceptionMessage
            });
        }
        
        // Throw the new generic exception to the user#
        throw new GenericException(exceptionMessage);
    }


    /**
     * @description Method to Switch the mapped subject between per user principal and Named Principal Mode
     *              as a Identity Type
     *              If per user principal is enabled use the "Lightweight - Auth Provider Util v2" method
     *              and populate the mapping fields for each user  that is allowed to get a token.
     * @param       authProviderConfiguration The configuration items for the custom authentication
     *                                        provider that have been configured in the custom metadata
     *                                        type.
     * @return      The subject that will be part of the JWT sub parameter
     */
    private String getSubject(Map<String,String> authProviderConfiguration){
        
        // Check if the per user principal is enabled
        if(Boolean.valueOf(authProviderConfiguration.get(ENABLE_PER_USER_MODE_FIELD_NAME))){
            
            // If no user mapping exists throw an error
            if(! (Boolean) getAuthProviderUtil().call('checkUserMappingExists', new Map<String, Object> { 
                'authProviderName' => authProviderConfiguration.get(AUTH_PROVIDER_NAME_FIELD_NAME)?.trim(),
                'userId'           => this.loggedInUserId
            })){
                throw new SubjectException(
                    String.format(
                        NO_USER_MAPPING_MSG,
                        new String[]{authProviderConfiguration.get(AUTH_PROVIDER_NAME_FIELD_NAME), this.loggedInUserId}
                    )
                );
            }

            // Return the subject from the user mapping record related to this user and auth provider
            return (String) getAuthProviderUtil().call('getSubjectFromUserMapping', new Map<String, Object> { 
                'authProviderName' => authProviderConfiguration.get(AUTH_PROVIDER_NAME_FIELD_NAME)?.trim(),
                'userId'           => this.loggedInUserId
            });
        }
        
        // By default return the NamedPrincipal
        return authProviderConfiguration.get(JWT_SUBJECT_FIELD_NAME)?.trim();
    }


    /**
     * @description Method to set the user id for the logged in user
     * @param  callbackState The callback state containing the the cookie headers
     */
    @TestVisible
    private void setLoggedInUserDetails(Auth.AuthProviderCallbackState callbackState){
     
        // Get the data for the  logged in user based on the cookie header
        loggedInUserData = (Auth.UserData) getAuthProviderUtil().call('getAuthUserDataFromCookieHeader', new Map<String, Object> { 
            'cookieHeader' => (!Test.IsRunningTest()) ? callbackState.headers.get('Cookie') : TEST_COOKIE_HEADER
        });
        // Extract the user Id for ease of use later
        loggedInUserId = loggedInUserData.identifier;
    }

    
    /**
     * @description Method to get an instance of the AuthProviderUtil class.
     *              This option requires the "Lightweight - Auth Provider Util v2" (04t4K000002Jv1tQAC)
     *              package to be installed
     * @return      Instance of the AuthProviderUtil class
     * @throws      GenericException The lwt.AuthProviderUtil class does not exist.
     */
    @TestVisible
    private Callable getAuthProviderUtil(){
        if(this.authProviderUtil == null){
            
            // Allow for testing a callable method
            if(Test.isRunningTest()){return (Callable) utl.Clbl.getInstance();}
            
            // The separately installed optional utility still belongs to lwt.
            // Resolve it explicitly across namespaces; it is not part of this package. 
            this.authProviderUtil = (Callable) Type.forName('lwt.AuthProviderUtil')?.newInstance();
            
            // Throw an error if the package is not installed
            // Add Test check here so the test does not fail in case the package is installed
            if(this.authProviderUtil == null){
                throw new GenericException(MISSING_UTIL_PACKAGE_MSG);
            }
        }
        return this.authProviderUtil;
    }


    /**
     * @description Method that generates the JWT, JWS and HTTP Request to retrieve an access token
     *              from the configured token endpoint.
     * @param       authProviderConfiguration The configuration items for the custom authentication
     *                                        provider that have been configured in the custom metadata
     *                                        type.
     * @param       flowType                  The type of login flow (Initial or Refresh)
     * @param       success                   Inidcator if the login was successful or not
     * @param       providerType              Optional description of the provider. This is handy when you
     *                                        have chained callouts.
     * @param       callout                   The callout details for error logging
     */
    @SuppressWarnings('PMD.ExcessiveParameterList')
    private void handleInsertHistoryRecord(Map<String,String> authProviderConfiguration, String flowType, Boolean success, String providerType, utl.Rst callout){
        // If login history is enabled, create a login history entry
        if(Boolean.valueOf(authProviderConfiguration.get(ENABLE_LOGIN_HISTORY_FIELD_NAME))){
            getAuthProviderUtil().call('insertLoginHistoryRecord', new Map<String, Object> { 
                'authProviderName' => authProviderConfiguration.get(AUTH_PROVIDER_NAME_FIELD_NAME)?.trim(),
                'userId'           => loggedInUserId,
                'flowType'         => flowType,
                'timestamp'        => Datetime.now(),
                'success'          => success,
                'providerType'     => providerType,
                'loginInfo'        => success ? null : callout?.getResponse()?.getBody()
            });
        }
    }


    /** **************************************************************************************************** **
     **                                      PRIVATE EXCEPTION CLASSES                                       **
     ** **************************************************************************************************** **/
    /**
     * @description Custom Exception thrown when there is an issue generating the JWS.
     */
    @TestVisible
    private class JwsException    extends Exception{}


    /**
     * @description Custom Exception thrown when there is an issue generating the token.
     */
    @TestVisible
    private class TokenException  extends Exception{}


    /**
     * @description Custom Exception thrown when there is an issue related the subject
     */
    @TestVisible
    private class SubjectException extends Exception{}


    /**
     * @description Custom Exception thrown when there is an issue generating the token.
     */
    @TestVisible
    private class GenericException extends Exception{}


    /** **************************************************************************************************** **
     **                                    PRIVATE DATA STRUCTURE CLASSES                                    **
     ** **************************************************************************************************** **/
    /**
     * @description     Class representing the data strcuture of an OAuth Token Response as described in standard:
     *                  https://datatracker.ietf.org/doc/html/rfc6749#section-4.2.2
     * @false-positives Namings conventions have to match the JSON response format in order to properly
     *                  deserialize.  In this case the naming conventions will not follow standard
     *                  conventions to accomodate this
     */
    @SuppressWarnings('PMD.VariableNamingConventions, PMD.FieldNamingConventions')
    @TestVisible
    private class TokenResponse{
        
        // Required
        public String access_token;
        public String token_type;
        public String error;

        // Optional
        public String expires_in;
        public String scope;
        public String state;
    }
}
