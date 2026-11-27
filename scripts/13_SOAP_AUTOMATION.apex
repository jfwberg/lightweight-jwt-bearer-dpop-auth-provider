/**
 * @author      Justus van den Berg (jfwberg@gmail.com)
 * @date        November 2026
 * @description An example of using the metadata API WSDL methods to create a 
 *              Salesforce example connection using the generic JWT Bearer provider.
 * 
 * @note        !! ONLY USE IN SANDBOXES AND NEVER USE THIS IN PRODUCTION OR FULL SANDBOX     !!
 *              !! SPEAK WITH YOUR SECURITY EXPERTS ON HOW TO SECURELY IMPLEMENT             !!
 * 
 * @Steps       01 - Create Certificate metadata
 *              02 - Create PermissionSet metadata
 *              03 - Create RemoteSiteSetting metadata
 *              04 - Read Certificate metadata content for use in the External Client App
 *              05 - Create ExternalClientApplication metadata
 *              06 - Create ExtlClntAppConfigurablePolicies metadata
 *              07 - Create ExtlClntAppOauthSettings metadata
 *              08 - Create ExtlClntAppGlobalOauthSettings metadata
 *              09 - Create ExtlClntAppOauthConfigurablePolicies metadata
 *              10 - Read the External Client App and extract the Consumer Key
 *              11 - Create CustomMetadata for Auth Provider Configuration
 *              12 - Create AuthProvider 
 *              13 - Create ExternalCredential 
 *              14 - Create NamedCredential
 *              15 - Update the permission set with external credential principal access
 *              16 - Assign the permission set to the running user
 *              17 - Email org details to a recipient (could be a web-service callout)
 */
// App settings
String appName      = 'Home_Org';
String appLabel     = 'Home Org';

// Auth provider Metadata details
String authProviderMtdType        = Schema.oauth__JwtBearerDPoPAuthProvider__mdt.SObjectType.toString();

// Base URL
String orgDomainUrl  = Url.getOrgDomainUrl().toExternalForm();

// Required for namespaced Scratch Orgs
String appNamespace = ([SELECT NamespacePrefix FROM Organization LIMIT 1]?.NamespacePrefix);
       appNamespace = (String.isNotBlank(appNamespace)) ? appNamespace + '__' : '';

// Sandbox check for audience URL 
Boolean isSandbox   = [SELECT IsSandbox FROM Organization LIMIT 1]?.IsSandbox ?? false;

// User Details
String userId       = UserInfo.getUserId();
String userName     = UserInfo.getUserName();
String userEmail    = UserInfo.getUserEmail();

// Temporary variables
String consumerKey;
String certificateContent;


/**
 * 01- CREATE THE CERTIFICATE TO BE USED BY THE CONNECTED APP
 */
try {
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'Certificate',
            new Map<String,Object>{
                'fullName'             => appName,
                'caSigned'             => false,
                'expirationDate'       => Datetime.now().addYears(2).format('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'').toString(),
                'keySize'              => 4096,
                'privateKeyExportable' => true,
                'masterLabel'          => appLabel
            }
        )
        .addCredMetadata(
            'Certificate',
            new Map<String,Object>{
                'fullName'             => appName + '_DPoP',
                'caSigned'             => false,
                'expirationDate'       => Datetime.now().addYears(2).format('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'').toString(),
                'keySize'              => 2048,
                'privateKeyExportable' => true,
                'masterLabel'          => appLabel + ' DPoP'
            }
        )
        .getXsr()
    ; 
    System.debug(xsr);

    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'Certificate')){
        System.debug(result);
    }
    
}catch(soap.Wsdl.SoapApiException e){
    System.debug(e.getMessage());
}


/**
 * 02 - CREATE THE PERMISSION SET
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'PermissionSet',
            new Map<String,Object>{
                'fullName'      => appName,
                'label'         => appLabel,
                'description'   => 'Provides access to the ' + appLabel + ' External Client App and Named Credential'
            }
        )
        .getXsr()
    ;
    
    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'PermissionSet')){
        System.debug(result);
    }
    
    
    //System.debug('Successfully upserted Permission Set');

}catch(soap.Wsdl.SoapApiException e){
    System.debug(e.getMessage());
}


/**
 * 03 - CREATE THE REMOTE SITE SETTING
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'RemoteSiteSetting',
            new Map<String,Object>{
                'fullName'                  => appName  + '_My_Domain_Url',
                'description'               => appLabel + ' My Domain URL',
                'disableProtocolSecurity'   => false,
                'isActive'                  => true,
                'url'                       => orgDomainUrl
            }
        )
        .getXsr()
    ;

    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'RemoteSiteSetting')){
        System.debug(result);
    }

}catch(soap.Wsdl.SoapApiException e){
    System.debug(e.getMessage());
}


/**
 * 04 - READ THE CERTIFICATE METADATA TO GET THE CERTIFICATE DATA
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('readMetadata')
        .setItemMetadataType('Certificate')
        .addItemMetadataFullName(appName)
        .getXsr()
    ;
    
    certificateContent = soap.Util.readSingleValue(xsr, 'content');
    
    System.debug('Successfully read the Certificate content. Lenght: ' + certificateContent?.length());
    
}catch(soap.Wsdl.SoapApiException e){
    System.debug(e.getMessage());
}


/**
 * 05 - CREATE EXTERNAL CLIENT APP
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'ExternalClientApplication',
            new Map<String,Object>{
                'fullName'              => appName,
                'label'                 => appLabel,
                'description'           => 'External Client Application that connects to the "Home" Org.',
                'contactEmail'          => UserInfo.getUserEmail(),
                'distributionState'     => 'Local',
                'orgScopedExternalApp'  => UserInfo.getOrganizationId() + ':' + appName
            }
        )    
        .getXsr()
    ;
    
    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'ExternalClientApplication')){
        System.debug(result);
    }

}catch(soap.Wsdl.SoapApiException e){
    System.debug(e.getMessage());
}


/**
 * 06 - CREATE EXTL_CLNT_APP_CONFIGURABLE_POLICIES
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'ExtlClntAppConfigurablePolicies',
            new Map<String,Object>{
                'fullName'                  => appName + '_plcy',
                'label'                     => appName + '_plcy',
                'externalClientApplication' => appName,
                'isEnabled'                 => true,
                'isOauthPluginEnabled'      => true
            }
        )    
        .getXsr()
    ;
    
    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'ExtlClntAppConfigurablePolicies')){
        System.debug(result);
    }

}catch(soap.Wsdl.SoapApiException e){
    System.debug(e.getMessage());
}


/**
 * 07 - CREATE EXTL_CLNT_APP_OAUTH_SETTINGS
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'ExtlClntAppOauthSettings',
            new Map<String,Object>{
                'fullName'                  => appName + '_oauth',
                'commaSeparatedOauthScopes' => 'Api, Web, RefreshToken, SFApiPlatform, MCP',
                'externalClientApplication' => appName,
                'isFirstPartyAppEnabled'    => false,
                'label'                     => appName + '_oauth'
            }
        )
        .getXsr()
    ;
    
    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'ExtlClntAppOauthSettings')){
        System.debug(result);
    }

}catch(soap.Wsdl.SoapApiException e){
    System.debug(e.getMessage());
}


/**
 * 08 - CREATE EXTL_CLNT_APP_GLOBAL_OAUTH_SETTINGS
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        
        .addCredMetadata(
            'ExtlClntAppGlobalOauthSettings',
            new Map<String,Object>{
                'fullName'                          => appName + '_glbloauth',
                'label'                             => appName + '_glbloauth',
                'callbackUrl'                       => orgDomainUrl + '/services/oauth2/callback',
                'certificate'                       => certificateContent,
                'externalClientApplication'         => appName,
                'isClientCredentialsFlowEnabled'    => false,
                'isCodeCredFlowEnabled'             => false,
                'isCodeCredPostOnly'                => false,
                'isConsumerSecretOptional'          => false,
                'isDeviceFlowEnabled'               => false,
                'isIntrospectAllTokens'             => false,
                // Set to false, formula limit will be to large, so this will result in 
                // an invalid connection
                'isNamedUserJwtEnabled'             => false,
                'isPkceRequired'                    => true,
                'isRefreshTokenRotationEnabled'     => false,
                'isSecretRequiredForRefreshToken'   => true,
                'isSecretRequiredForTokenExchange'  => true,
                'isTokenExchangeEnabled'            => false,
                'shouldRotateConsumerKey'           => false,
                'shouldRotateConsumerSecret'        => false,
                'isDPopEnabled'                     => true
            }
        )
        .setApiVersion('v68.0')
        .getXsr()
    ;
    
    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'ExtlClntAppGlobalOauthSettings')){
        System.debug(result);
    }

}catch(soap.Wsdl.SoapApiException e){
    System.debug(e.getMessage());
}


/**
 * 09 - CREATE EXTL_CLNT_APP_OAUTH_CONFIGURABLE_POLICIES
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
         .addCredMetadata(
            'ExtlClntAppOauthConfigurablePolicies',
            new Map<String,Object>{
                'fullName'                          => appName + '_oauthPlcy',
                'label'                             => appName + '_oauthPlcy',
                'externalClientApplication'         => appName,
                'commaSeparatedPermissionSet'       => appName,
                'ipRelaxationPolicyType'            => 'Enforce',
                'isClientCredentialsFlowEnabled'    => false,
                'isGuestCodeCredFlowEnabled'        => false,
                'isTokenExchangeFlowEnabled'        => false,
                'permittedUsersPolicyType'          => 'AdminApprovedPreAuthorized',
                'refreshTokenPolicyType'            => 'SpecificLifetime',
                'refreshTokenValidityPeriod'        => '365',
                'refreshTokenValidityUnit'          => 'Days',
                'requiredSessionLevel'              => 'STANDARD'
            }
        )       
        .getXsr()
    ;
    
    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'ExtlClntAppOauthConfigurablePolicies')){
        System.debug(result);
    }

}catch(soap.Wsdl.SoapApiException e){
    System.debug(e.getMessage());
}


/**
 * 10 - READ THE CONNECTED APP ID TO BE USED IN THE NAMED CREDENTIAL
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('readMetadata')
        .setItemMetadataType('ExtlClntAppGlobalOauthSettings')
        .addItemMetadataFullName(appName + '_glbloauth')
        .getXsr()
    ;

    consumerKey = soap.Util.readSingleValue(xsr, 'consumerKey');
    
    System.debug('Successfully read the Connected App Id:' + consumerKey);

}catch(soap.Wsdl.SoapApiException e){
    System.debug(e.getMessage());
}




/**
 * 11 - CREATE A CUSTOM AUTH PROVIDER CONFIGURATION METADATA (must be before auth provider)
 */
try{

    // Field names and values
    Map<String,Object> fieldValueMap = new Map<String,Object>{
            oauth__JwtBearerDPoPAuthProvider__mdt.oauth__Auth_Provider_Name__c.toString()             => appName,
            oauth__JwtBearerDPoPAuthProvider__mdt.oauth__JWT_Issuer__c.toString()                     => consumerKey,
            oauth__JwtBearerDPoPAuthProvider__mdt.oauth__DPoP_Certificate_Name__c.toString()          => appName + '_DPoP',
            oauth__JwtBearerDPoPAuthProvider__mdt.oauth__DPoP_Nonce_TTL_Seconds__c.toString()         => 82800,
            oauth__JwtBearerDPoPAuthProvider__mdt.oauth__Enable_DPoP__c.toString()                    => true,
            oauth__JwtBearerDPoPAuthProvider__mdt.oauth__Enable_Error_Logging__c.toString()           => true,
            oauth__JwtBearerDPoPAuthProvider__mdt.oauth__Enable_Login_History__c.toString()           => true,
            oauth__JwtBearerDPoPAuthProvider__mdt.oauth__Enable_Per_User_Login_Logging__c.toString()  => false,
            oauth__JwtBearerDPoPAuthProvider__mdt.oauth__Enable_Per_User_Mode__c.toString()           => false,
            oauth__JwtBearerDPoPAuthProvider__mdt.oauth__JWT_Subject__c.toString()                    => userName,
            oauth__JwtBearerDPoPAuthProvider__mdt.oauth__JWT_Audience__c.toString()                   => (isSandbox ? 'https://test.salesforce.com' : 'https://login.salesforce.com'),
            oauth__JwtBearerDPoPAuthProvider__mdt.oauth__JWT_Signing_Certificate_Name__c.toString()   => appName,
            oauth__JwtBearerDPoPAuthProvider__mdt.oauth__Token_Endpoint_URL__c.toString()             => orgDomainUrl + '/services/oauth2/token'
    };

    // Metadata body
    Map<String,Object> credMetadataMap = new Map<String,Object>{
        'fullName'                          => authProviderMtdType + '.' + appName,
        'label'                             => appLabel,
        'values'                            => new List<Map<String,Object>>()
    };

    // Add field metadata
    for(String fieldName : fieldValueMap.keySet()){
        ((List<Map<String,Object>>)credMetadataMap.get('values')).add(
            new Map<String,Object>{
                'field' => fieldName,
                'value' => fieldValueMap.get(fieldName)
            }
        );
    }

    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
         .addCredMetadata(
            'CustomMetadata',
            credMetadataMap
        )       
        .getXsr()
    ;

    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'CustomMetadata')){
        System.debug(result);
    }

}catch(soap.Wsdl.SoapApiException e){
    System.debug(e.getMessage());
}


/**
 * 12 - CREATE A CUSTOM AUTH PROVIDER
 */
// [TO IMPLEMENT]
try{

    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
         .addCredMetadata(
            'AuthProvider',
            new Map<String,Object>{
                'fullName'                      => appName,
                'customMetadataTypeRecord'      => authProviderMtdType + '.' + appName,
                'executionUser'                 => userName,
                'friendlyName'                  => appLabel,
                'includeOrgIdInIdentifier'      => false,
                'isPkceEnabled'                 => true,
                'plugin'                        => 'oauth__JwtBearerDPoPAuthProvider', // <-- FIX THIS nicely
                'providerType'                  => 'Custom',
                'requireMfa'                    => false,
                'sendAccessTokenInHeader'       => false,
                'sendClientCredentialsInHeader' => false,
                'sendSecretInApis'              => false
            }
        )       
        .getXsr()
    ;

    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'AuthProvider')){
        System.debug(result);
    }

}catch(soap.Wsdl.SoapApiException e){
    System.debug(e.getMessage());
}


/**
 * 13 - CREATE EXTERNAL CREDENTIAL
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'ExternalCredential',
            new Map<String,Object>{
                'fullName'               => appName,
                'label'                  => appLabel,
                'authenticationProtocol' => 'Oauth',
                'externalCredentialParameters' => new Object[]{
                    new Map<String,Object>{
                        'parameterGroup'  => 'PER_USER_PRINCIPAL',
                        'parameterName'   => 'PER_USER_PRINCIPAL',
                        'parameterType'   => 'PerUserPrincipal',
                        'sequenceNumber'  => 10
                    },
                    new Map<String,Object>{
                        'parameterGroup'  => 'NAMED_PRINCIPAL',
                        'parameterName'   => 'NAMED_PRINCIPAL',
                        'parameterType'   => 'NamedPrincipal',
                        'sequenceNumber'  => 20
                    },
                    new Map<String,Object>{
                        'authProvider'    => appName,
                        'parameterGroup'  => 'DefaultGroup',
                        'parameterName'   => 'AuthProvider',
                        'parameterType'   => 'AuthProvider'
                        
                    }
                }
            }
        )
        .getXsr()
    ;
    
    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'ExternalCredential')){
        System.debug(result);
    }

}catch(soap.Wsdl.SoapApiException e){
    System.debug(e.getMessage());
}
   

/**
 * 14 - CREATE NAMED CREDENTIAL
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'NamedCredential',
            new Map<String,Object>{
                'fullName'                    => appName,
                'label'                       => appLabel,
                'allowMergeFieldsInBody'      => true,
                'allowMergeFieldsInHeader'    => true,
                'calloutStatus'               => 'Enabled',
                // DPoP callers construct Authorization explicitly; automatic Bearer
                // generation would overwrite the resource script's DPoP header.
                'generateAuthorizationHeader' => false,
                'namedCredentialType'         => 'SecuredEndpoint',
                'namedCredentialParameters'   => new Object[]{
                    new Map<String,Object>{
                        'parameterName'     => 'Url',
                        'parameterType'     => 'Url',
                        'parameterValue'    => orgDomainUrl
                    },
                    new Map<String,Object>{
                        'externalCredential'=> appName,
                        'parameterName'     => 'ExternalCredential',
                        'parameterType'     => 'Authentication'
                    },
                    new Map<String,Object>{
                        'parameterName'   => 'AllowedNamespace_' +  EncodingUtil.convertToHex(Crypto.generateDigest('sha256',Blob.valueOf('utl' ))).substring(0,14),
                        'parameterType'   => 'AllowedManagedPackageNamespaces',
                        'parameterValue'  => 'utl'
                    },
                    new Map<String,Object>{
                        'parameterName'   => 'AllowedNamespace_' +  EncodingUtil.convertToHex(Crypto.generateDigest('sha256',Blob.valueOf('oauth'))).substring(0,14),
                        'parameterType'   => 'AllowedManagedPackageNamespaces',
                        'parameterValue'  => 'oauth'
                    },
                    new Map<String,Object>{
                        'parameterName'   => 'AllowedNamespace_' +  EncodingUtil.convertToHex(Crypto.generateDigest('sha256',Blob.valueOf('saml2' ))).substring(0,14),
                        'parameterType'   => 'AllowedManagedPackageNamespaces',
                        'parameterValue'  => 'saml2'
                    },
                    new Map<String,Object>{
                        'parameterName'   => 'AllowedNamespace_' +  EncodingUtil.convertToHex(Crypto.generateDigest('sha256',Blob.valueOf('soap'))).substring(0,14),
                        'parameterType'   => 'AllowedManagedPackageNamespaces',
                        'parameterValue'  => 'soap'
                    },
                    new Map<String,Object>{
                        'sequenceNumber'  => 1,
                        'parameterName'   => 'x-lightweight-id',
                        'parameterType'   => 'HttpHeader',
                        'parameterValue'  => 'oauth-jwt-bearer-dpop'
                    }
                }
            }
        )
        .getXsr()
    ;
    
    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'NamedCredential')){
        System.debug(result);
    }
    
}catch(soap.Wsdl.SoapApiException e){
    System.debug(e.getMessage());
}
   

/**
 * 15 - UPDATE THE PERMISSION SET WITH EXTERNAL CREDENTIAL ACCESS
 */
try{
    XmlStreamReader xsr = new soap.MdtWsdl('upsertMetadata')
        .addCredMetadata(
            'PermissionSet',
            new Map<String,Object>{
                'fullName'                              => appName,
                'label'                                 => appLabel,
                'description'                           => 'Provides access to the ' + appLabel + ' External Client App, Named Credential and External Credential',
                'externalCredentialPrincipalAccesses'   => new Object[]{
                    new Map<String,Object>{
                        'enabled'                       => true,
                        'externalCredentialPrincipal'   => appNamespace + appName + '-NAMED_PRINCIPAL'
                    },
                    new Map<String,Object>{
                        'enabled'                       => true,
                        'externalCredentialPrincipal'   => appNamespace + appName + '-PER_USER_PRINCIPAL'
                    }
                }
            }
        )
        .getXsr()
    ;
    
    for(soap.Util.MdtCrudResult result : soap.Util.handleMdtCrudResponse(xsr, 'PermissionSet')){
        System.debug(result);
    }

}catch(soap.Wsdl.SoapApiException e){
    System.debug(e.getMessage());
}


/**
 * 16 - ASSIGN PERMISSION SET
 */
String permSetId = [SELECT Id FROM PermissionSet WHERE Name = :appName LIMIT 1].Id;

// Assign the permission set if it is not already assigned
if([SELECT Id FROM PermissionSetAssignment WHERE PermissionSetId = :permSetId AND AssigneeId = :userId LIMIT 1]?.Id == null){
    insert new PermissionSetAssignment(
        AssigneeId      = userId,
        PermissionSetId = permSetId
    );

    System.debug('Inserting new permission set assignment');
}


/**
 * RUN AFTER INSTALLATION TO PREVENT DML ERROR
 */
/*
// Create an OOTB 
insert new lwt__Auth_Provider_User_Mapping__c(
    lwt__User__c                    = UserInfo.getUserId(),
    lwt__Auth_Provider_Name__c      = 'Home_Org',
    lwt__Target_User_Identifier__c  = UserInfo.getUserName()
);
*/


/**
 * 17 - SEND AND EMAIL TO THE ADMIN TO NOTIFY  A NEW ORG IS READY FOR CONNECTION
 */
try{
    System.debug('Sending Email With External Client App Details...');

    Messaging.SingleEmailMessage message = new Messaging.SingleEmailMessage();
    message.setSaveAsActivity(false);
    message.toAddresses   = new String[] { userEmail };
    message.subject       = 'New Org Connected - ' + appLabel;

    // Create the email body
    message.plainTextBody = 'Org domain url: '   + orgDomainUrl  + '\n';
    message.plainTextBody+= 'Connected App Id: ' + consumerKey   + '\n';
    message.plainTextBody+= 'User name: '        + userName;

    // Send the messages
    Messaging.SendEmailResult[] results = Messaging.sendEmail(new List<Messaging.SingleEmailMessage> {message});

}catch(System.EmailException e){
    System.debug('Email error: ' + e.getMessage());
}
