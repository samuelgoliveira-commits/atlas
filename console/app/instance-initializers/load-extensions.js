/**
 * Load extensions from the API using ExtensionManager
 * This must run before other initializers that depend on extensions
 */
export async function initialize(appInstance) {
    const application = appInstance.application;
    const extensionManager = appInstance.lookup('service:universe/extension-manager');

    // Extensions are optional for the public Supabase login shell. Start the
    // legacy/API-dependent load in the background so a missing Laravel API
    // cannot prevent Ember from rendering the authentication route.
    extensionManager.loadExtensions(application).catch((error) => {
        console.error('[load-extensions] Error:', error);
    });
}

export default {
    name: 'load-extensions',
    initialize,
};
