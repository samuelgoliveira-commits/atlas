import Base from 'ember-simple-auth/authenticators/base';
import { inject as service } from '@ember/service';

export default class SupabaseAuthenticator extends Base {
    @service supabase;

    async restore() {
        const session = await this.supabase.getSession();
        if (!session?.access_token) {
            throw new Error('Supabase session not found.');
        }
        return this.sessionData(session);
    }

    async authenticate(credentials = {}) {
        if (credentials.session?.access_token) {
            return this.sessionData(credentials.session);
        }

        const { email, identity, password } = credentials;
        const data = await this.supabase.signInWithPassword(email ?? identity, password);
        if (!data?.session?.access_token) {
            throw new Error('Supabase did not return an access token.');
        }
        return this.sessionData(data.session);
    }

    async invalidate() {
        await this.supabase.signOut();
    }

    sessionData(session) {
        return {
            token: session.access_token,
            refresh_token: session.refresh_token,
            user: session.user?.id,
            expires_at: session.expires_at ? session.expires_at * 1000 : Date.now() + 3600 * 1000,
            provider: 'supabase',
        };
    }
}
