import Service from '@ember/service';
import config from '@fleetbase/console/config/environment';
import { createClient } from '@supabase/supabase-js';
import window from 'ember-window-mock';

export default class SupabaseService extends Service {
    client = null;

    get enabled() {
        return Boolean(config.SUPABASE?.enabled && config.SUPABASE?.url && config.SUPABASE?.publishableKey);
    }

    get url() {
        return config.SUPABASE?.url;
    }

    get publishableKey() {
        return config.SUPABASE?.publishableKey;
    }

    getClient() {
        if (!this.enabled) return null;

        if (!this.client) {
            this.client = createClient(this.url, this.publishableKey, {
                auth: {
                    persistSession: true,
                    autoRefreshToken: true,
                    detectSessionInUrl: true,
                },
            });
        }

        return this.client;
    }

    async signInWithPassword(email, password) {
        const { data, error } = await this.getClient().auth.signInWithPassword({ email, password });
        if (error) throw error;
        return data;
    }

    async signInWithGoogle() {
        const { data, error } = await this.getClient().auth.signInWithOAuth({
            provider: 'google',
            options: { redirectTo: new URL(config.rootURL || '/', window.location.origin).toString() },
        });
        if (error) throw error;
        return data;
    }

    async signUp(email, password, metadata = {}) {
        const { data, error } = await this.getClient().auth.signUp({
            email,
            password,
            options: { data: metadata },
        });
        if (error) throw error;
        return data;
    }

    async restore(token) {
        if (!token) return null;
        const { data, error } = await this.getClient().auth.setSession({ access_token: token, refresh_token: '' });
        if (error) throw error;
        return data;
    }

    async getSession() {
        const { data, error } = await this.getClient().auth.getSession();
        if (error) throw error;
        return data.session;
    }

    async getUser() {
        const { data, error } = await this.getClient().auth.getUser();
        if (error) throw error;
        return data.user;
    }

    async signOut() {
        if (!this.enabled) return;
        const { error } = await this.getClient().auth.signOut();
        if (error) throw error;
    }

    async listOrganizations(userId) {
        const { data, error } = await this.getClient().from('organization_members').select('organization_id,status,joined_at,organizations(*)').eq('user_id', userId).eq('status', 'active');
        if (error) throw error;
        return (data ?? []).map((membership) => ({ ...(membership.organizations ?? {}), membership }));
    }

    async listRoles(userId) {
        const { data, error } = await this.getClient().from('user_roles').select('organization_id,roles(*)').eq('user_id', userId);
        if (error) throw error;
        return data ?? [];
    }

    async createOrganization(name, slug) {
        const { data, error } = await this.getClient().rpc('create_organization', {
            organization_name: name,
            organization_slug: slug,
        });
        if (error) throw error;
        return data;
    }

    async list(entity, { columns = '*', filters = {}, limit = 100, offset = 0, order = 'created_at.desc' } = {}) {
        let query = this.getClient()
            .from(entity)
            .select(columns)
            .range(offset, offset + limit - 1);
        Object.entries(filters).forEach(([key, value]) => {
            query = query.eq(key, value);
        });
        if (order) {
            const [column, direction = 'asc'] = order.split('.');
            query = query.order(column, { ascending: direction !== 'desc' });
        }
        const { data, error } = await query;
        if (error) throw error;
        return data ?? [];
    }

    async insert(entity, values) {
        const { data, error } = await this.getClient().from(entity).insert(values).select().single();
        if (error) throw error;
        return data;
    }

    async update(entity, id, values) {
        const { data, error } = await this.getClient().from(entity).update(values).eq('id', id).select().single();
        if (error) throw error;
        return data;
    }
}
