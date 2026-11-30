import Route from '@ember/routing/route';
import { inject as service } from '@ember/service';
import { action } from '@ember/object';
import removeBootLoader from '../../utils/remove-boot-loader';

export default class AuthLoginRoute extends Route {
    @service router;

    @action activate() {
        removeBootLoader();
    }

    /**
     * Authentication is disabled for the public Atlas deployment.
     * Keep this route as a compatibility redirect for old bookmarks.
     */
    beforeModel() {
        return this.router.replaceWith('console');
    }
}
