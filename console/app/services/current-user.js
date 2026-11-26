import FleetbaseCurrentUser from '@fleetbase/ember-core/services/current-user';
import { inject as service } from '@ember/service';

class Collection {
    constructor(items = []) {
        this.items = items;
    }

    toArray() {
        return this.items;
    }

    get length() {
        return this.items.length;
    }
}

class SupabaseRecord {
    constructor(attributes = {}) {
        Object.assign(this, attributes);
    }

    get(path) {
        return path.split('.').reduce((value, key) => value?.[key], this);
    }

    serialize() {
        return { ...this };
    }
}

export default class CurrentUserService extends FleetbaseCurrentUser {
    @service supabase;

    get usingSupabase() {
        return this.supabase.enabled;
    }

    async load() {
        if (!this.usingSupabase) return super.load();
        if (!this.session.isAuthenticated) return null;
        return this.resolveSupabaseUser();
    }

    async promiseUser(options = {}) {
        if (!this.usingSupabase) return super.promiseUser(options);
        if (!this.session.isAuthenticated) throw new Error('Failed to authenticate user.');

        const user = await this.resolveSupabaseUser();
        if (typeof options?.onUserResolved === 'function') options.onUserResolved(user);
        return user;
    }

    async loadPreferences() {
        if (!this.usingSupabase) return super.loadPreferences();
        await this.loadOrganizations();
        return this.organizations;
    }

    async loadLocale() {
        if (!this.usingSupabase) return super.loadLocale();
        const locale = this.user?.user_metadata?.locale ?? 'pt-br';
        this.setLocale(locale);
        return locale;
    }

    async loadWhois() {
        if (!this.usingSupabase) return super.loadWhois();
        this.whoisData = {};
        return this.whoisData;
    }

    async loadOrganizations() {
        if (!this.usingSupabase) return super.loadOrganizations();

        const rawOrganizations = await this.supabase.listOrganizations(this.user.id);
        const roleRows = await this.supabase.listRoles(this.user.id);
        const rolesByOrganization = new Map(roleRows.map((row) => [row.organization_id, Array.isArray(row.roles) ? row.roles[0] : row.roles]));
        const organizations = rawOrganizations.map((organization) => {
            const role = rolesByOrganization.get(organization.id) ?? { id: 'member', name: 'Member', slug: 'member' };
            return new SupabaseRecord({
                ...organization,
                role: new SupabaseRecord(role),
            });
        });

        this.organizations = organizations;
        this.setOption('organizations', organizations);
        this.company = organizations[0] ?? {};
        return organizations;
    }

    async loadCompany() {
        if (!this.usingSupabase) return super.loadCompany();
        return this.company;
    }

    getCompany() {
        if (!this.usingSupabase) return super.getCompany();
        return this.company;
    }

    async resolveSupabaseUser() {
        const authUser = await this.supabase.getUser();
        if (!authUser) throw new Error('Supabase user not found.');

        await this.loadOrganizationsForUser(authUser);
        return this.user;
    }

    async loadOrganizationsForUser(authUser) {
        const rawOrganizations = await this.supabase.listOrganizations(authUser.id);
        const roleRows = await this.supabase.listRoles(authUser.id);
        const rolesByOrganization = new Map(roleRows.map((row) => [row.organization_id, Array.isArray(row.roles) ? row.roles[0] : row.roles]));
        const organizations = rawOrganizations.map((organization) => {
            const role = rolesByOrganization.get(organization.id) ?? { id: 'member', name: 'Member', slug: 'member' };
            return new SupabaseRecord({ ...organization, role: new SupabaseRecord(role) });
        });
        const activeOrganization = organizations[0] ?? {};
        const metadata = authUser.user_metadata ?? {};
        const role = activeOrganization.role ?? new SupabaseRecord({ id: 'member', name: 'Member', slug: 'member' });
        const user = new SupabaseRecord({
            id: authUser.id,
            uuid: authUser.id,
            email: authUser.email,
            phone: authUser.phone,
            name: metadata.full_name ?? metadata.name ?? authUser.email,
            avatar_url: metadata.avatar_url,
            user_metadata: metadata,
            company_uuid: activeOrganization.id,
            company_name: activeOrganization.name,
            role_name: role.name,
            role,
            permissions: new Collection(),
            policies: new Collection(),
            locale: metadata.locale ?? 'pt-br',
        });

        this.organizations = organizations;
        this.company = activeOrganization;
        await this.setUser(user);
        return user;
    }
}
