import loadRuntimeConfig from '@fleetbase/console/utils/runtime-config';
import { debug } from '@ember/debug';

/**
 * Load Runtime Config Initializer
 *
 * Loads runtime configuration from fleetbase.config.json before the application boots.
 * This must run first to ensure all config is available for other initializers.
 *
 * Uses `before` to ensure it runs before any other initializers.
 *
 * @export
 * @param {Application} application
 */
export function initialize(application) {
    const startTime = performance.now();
    debug('[Runtime Config] Loading runtime configuration...');

    // The public shell already has safe build-time defaults and can boot while
    // the optional runtime JSON is fetched. Do not defer Ember readiness here:
    // a slow/unavailable config request must not leave the login screen stuck
    // on the static boot loader.
    (async () => {
        try {
            await loadRuntimeConfig();
            const endTime = performance.now();
            debug(`[Runtime Config] Runtime config loaded in ${(endTime - startTime).toFixed(2)}ms`);
        } catch (error) {
            console.error('[Runtime Config] Failed to load runtime config:', error);
        }
    })();
}

export default {
    name: 'load-runtime-config',
    initialize,
    // Run after intl polyfills are loaded, before socketcluster
    after: 'load-intl-polyfills',
    before: 'load-socketcluster-client',
};
