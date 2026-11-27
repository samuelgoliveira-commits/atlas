/**
 * Setup extensions by loading and executing their extension.js files
 * Runs after extensions are loaded from API
 */
export async function initialize(appInstance) {
    const universe = appInstance.lookup('service:universe');
    const extensionManager = appInstance.lookup('service:universe/extension-manager');

    // Extension setup is optional for the public shell. Do not hold Ember's
    // instance-initializer pipeline hostage to a legacy engine or API call.
    extensionManager.setupExtensions(appInstance, universe).catch((error) => {
        console.error('[setup-extensions] Error:', error);
    });
}

export default {
    name: 'setup-extensions',
    after: ['load-extensions', 'initialize-registries', 'initialize-widgets'],
    initialize,
};
