// Run after assigning Nonce_Admin, in its own transaction before any HTTP callout.
oauth.NonceAdmin.initialize();
System.debug('Nonce store initialized. Cleanup job: ' + oauth.NonceAdmin.scheduleCleanup());
