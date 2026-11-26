#!/usr/bin/env python3
"""Emit `-i <Folder/Request>` args for a Postman git-native collection directory,
in the collection's own order, with every DELETE — and any explicitly pinned
request — deferred to the end.

The collection doubles as published API reference, so its on-disk structure and
ordering must not change. Deferring at run time keeps full coverage without
letting one request destroy state the rest of the run still needs.

Two deferral rules, in ascending order of precedence:

  1. DELETE (heuristic). Any DELETE may strand a later request that reads the
     record, so all of them move to the tail.
  2. RUN_LAST (explicit). Session teardown cannot be expressed as a heuristic,
     because ordering matters *between* the deferred requests — see below.
"""
import os, re, sys

# Requests relocated to the very end of the run, in exactly the order listed.
# Keyed by collection directory name.
#
# Fleetbase API / Customers issues a Sanctum token (`Customer-Token`) and has
# three requests that destroy it:
#
#   * Logout Customer              revokes the token used on that request
#   * Logout All Customer Sessions revokes every token for the user
#   * Reset Customer Password      revokes every token as a side effect
#                                  (CustomerController::resetPassword calls
#                                  deleteUserTokens after setting the password)
#
# Deferring all three is not sufficient: whichever logout runs first leaves the
# other holding a dead token, so a fresh token has to be minted in between.
# Login Customer is relocated here to do exactly that — safe to move out of its
# natural position because Create a Customer already bootstraps customer_token
# earlier in the run via its afterResponse script.
#
# Reset Customer Password is a *public* route (no AuthenticateCustomerToken
# middleware) — it needs no token, it only destroys them — so it is free to run
# dead last.
# Request Customer Login SMS is pinned for a different reason: Create a Customer
# sends {{$randomPhoneNumber}}, and creating the customer Contact syncs that phone
# onto the linked User row — so after it runs, User.phone is a random number and
# looking the customer up by the fixed {{customer_phone}} 400s with "No customer
# with this phone number found". Update Authenticated Customer sends
# {{customer_phone}} and mirrors it back onto the User, so this request only
# succeeds once that has run. Pinning it to the head of the tail puts it after
# Update Authenticated Customer (order 9000) while keeping it before the logouts.
# It is a public route, so it needs no token.
# Deletes are deferred as a batch, and within that batch they keep folder order —
# which can delete a parent before its children. Zones carry a service_area, so
# Delete a Service Area (Service Areas sorts before Zones) cascaded the zone away and
# Delete a Zone then answered "Zone resource not found." — a 404 manufactured entirely
# by this script's own ordering, not by the API.
#
# Listed paths sort to the FRONT of the delete batch, in the order given. Add a child
# here whenever its parent's delete would remove it.
# Requests whose dependency lives in a LATER folder. The published collection's folder
# order is documentation, not a dependency graph — Cart sorts before Products, so
# Add Item to Cart fired before Create Product ever ran and {{product_id}} was unset,
# giving "Invalid product provided". These run after every ordinary request but BEFORE
# the deletes, in the order listed here.
# Requests that CANNOT be covered by a public-API contract run, with the reason. They are
# not emitted, so the job's result reflects only what the run can legitimately prove.
#
# This list is deliberately small and deliberately annotated. It is NOT a place to park a
# request that merely fails today — every entry states a structural reason the public API
# cannot reach it. Each one is echoed on every run so it stays visible rather than rotting.
EXCLUDED = {}

# A documented request that a workflow runs more than once. The CLI honours repeated -i
# flags, so the cycle is expressed here rather than by inventing extra requests.
#
# Completing an order means advancing every service stop: Get Order Next Activity to see
# what is available, then Update Order Activity to apply it — once per stop, exactly as
# navigator-app does. The collection's order carries four waypoints plus a pickup and a
# dropoff — but a stop usually takes MORE than one activity to clear (arrive, then
# complete), so `times` is well above the stop count rather than equal to it.
#
# A surplus cycle used to be a counted failure: once the flow is exhausted updateActivity
# answers "Order is already completed." with a 400. The collection now absorbs that
# itself — Get Order Next Activity records an empty answer as `order_flow_exhausted`, and
# Update Order Activity then asserts the documented 400 (`expected_status`) instead of a
# 2xx. (Skipping the surplus passes with pm.execution.skipRequest looked cleaner, but the
# Postman CLI counts a skipped request as "Request could not be completed" and exits 1.)
# So `times` only has to be an upper bound: a flow that needs more passes than this fails
# at Complete an Order with "Not all waypoints completed", and the fix is to raise it, not
# to treat it as an API problem. Six stops took eleven passes.
#
# `then` runs after the cycle, which is the only way Complete an Order can see every
# waypoint COMPLETED.
CYCLES = {
    'Fleetbase API': {
        'sequence': [
            'Orders/Get Order Next Activity',
            'Orders/Update Order Activity',
        ],
        'times': 16,
        'then': ['Orders/Complete an Order'],
    },
}

RUN_LATE = {
    'Fleetbase API': [
        'Orders/Update an Order',       # needs {{service_quote_id}} from Service Quotes/Query Service Quotes
        # {{qr_code}} is decoded from the PNG that Tracking Numbers/Create a Tracking
        # Number returns, which runs in a later folder.
        'Orders/Capture QR Code for Order',
    ],
}

DELETE_FIRST = {
    'Fleetbase API': [
        'Zones/Delete a Zone',            # cascades with Service Areas/Delete a Service Area
        # Delete an Order (Orders sorts before both Tracking folders) soft-deletes the
        # order's tracking number and every status on it, so both deletes answered
        # "resource not found." The status goes first: it hangs off the number.
        'Tracking Statuses/Delete a Tracking Status',
        'Tracking Numbers/Delete a Tracking Number',
    ],
}

RUN_LAST = {
    'Fleetbase API': [
        'Customers/Request Customer Login SMS',     # needs User.phone restored by Update Me
        'Customers/Logout Customer',                # revokes the current token
        'Customers/Login Customer',                 # re-mints customer_token
        'Customers/Logout All Customer Sessions',   # revokes every token
        'Customers/Reset Customer Password',        # public route, no token needed
    ],
}

root = sys.argv[1]
def field(path, key, default=None):
    try:
        m = re.search(rf'^{key}:\s*(\S+)', open(path, encoding='utf-8').read(), re.M)
        return m.group(1) if m else default
    except OSError:
        return default

# Pinned order for this collection, as {path: index}. Unknown collection => {}.
run_last = {p: i for i, p in enumerate(RUN_LAST.get(os.path.basename(root.rstrip('/')), []))}
delete_first = {p: i for i, p in enumerate(DELETE_FIRST.get(os.path.basename(root.rstrip('/')), []))}
# RUN_LATE is emitted verbatim rather than folded into the sort, so a request may appear
# in it more than once. The CLI honours repeated -i flags, which is how the customer
# collection gets a second cart out of Retrieve or Create Cart without inventing a
# request. A path listed here is removed from the ordinary phase entirely — if it also
# needs to run early, list it early here.
run_late_seq = list(RUN_LATE.get(os.path.basename(root.rstrip('/')), []))
run_late     = set(run_late_seq)
cycles = CYCLES.get(os.path.basename(root.rstrip('/')), {})
cycled = set(cycles.get('sequence', [])) | set(cycles.get('then', []))
excluded = EXCLUDED.get(os.path.basename(root.rstrip('/')), {})

def line_value(path, key):
    """Read a scalar whose value may contain spaces, e.g. `name: A long title`.

    field() stops at the first token, which silently truncated request names to
    their first word and made every -i miss.
    """
    try:
        m = re.search(rf'^{key}:[ \t]*(.+?)[ \t]*$', open(path, encoding='utf-8').read(), re.M)
    except OSError:
        return None
    if not m:
        return None
    return m.group(1).strip().strip('"').strip("'")


items = []
seen = set()
for folder in os.listdir(root):
    d = os.path.join(root, folder)
    if not os.path.isdir(d) or folder.startswith('.'):
        continue
    forder = int(field(os.path.join(d, '.resources', 'definition.yaml'), 'order', 10**9))
    for fn in os.listdir(d):
        if not fn.endswith('.request.yaml'):
            continue
        p = os.path.join(d, fn)
        # Prefer the request's declared name over the filename. They usually match,
        # but the on-disk name is truncated at 60 characters, so a longer request
        # (e.g. a customer request to create a new customer) ends up with a filename the
        # collection does not know. `-i` then
        # fails to match it and the CLI aborts the ENTIRE run with 0 requests executed.
        name = (line_value(p, 'name') or fn[:-len('.request.yaml')])
        method = (field(p, 'method', '?') or '?').upper()
        rorder = int(field(p, 'order', 10**9))
        path = f'{folder}/{name}'
        seen.add(path)
        if path in cycled:
            # Emitted by the cycle block after the ordinary phase, in dependency order.
            continue
        if path in run_late:
            # Emitted verbatim from run_late_seq after the ordinary phase, so that a
            # request listed twice actually runs twice.
            continue
        if path in excluded:
            # Reported every run so an exclusion cannot quietly become permanent.
            print(f'::notice::excluded from the contract run — {path}: {excluded[path]}', file=sys.stderr)
            continue
        if path in run_last:
            # Phase 3 sorts after the DELETEs: "pinned last" means last, and
            # explicit intent beats the heuristic. Nothing in Fleetbase API
            # currently deletes the customer's Contact or User, so the relative
            # order of phases 1 and 2 is inert today — but a future RUN_LAST
            # entry that depends on a record a DELETE removes would need this.
            phase, primary, secondary = 3, run_last[path], 0
            sort_folder = ''
        elif method == 'DELETE' and path in delete_first:
            # Negative primary sorts ahead of every folder-ordered delete, since
            # forder is always non-negative.
            phase, primary, secondary = 2, delete_first[path] - len(delete_first), 0
            sort_folder = ''
        else:
            phase, primary, secondary = (2 if method == 'DELETE' else 0), forder, rorder
            sort_folder = folder
        items.append((phase, primary, sort_folder, secondary, name, path))

ordered = sorted(items)

# Phases 0 and 1 are the ordinary and run-late requests; 2 and 3 are the deletes and the
# session teardown. The cycle goes between them: everything that sets the order up has
# run, and nothing has torn it down yet — Delete an Order is in phase 2.
for key in ordered:
    if key[0] <= 1:
        print(key[-1])

for path in run_late_seq:
    print(path)

for _ in range(cycles.get('times', 0)):
    for path in cycles['sequence']:
        print(path)
for path in cycles.get('then', []):
    print(path)

for key in ordered:
    if key[0] > 1:
        print(key[-1])

for path in cycled:
    if path not in seen:
        print(f'::warning::CYCLES entry not found in collection: {path}', file=sys.stderr)

# A rename in the postman repo would silently un-pin a request and quietly
# reintroduce the token-revocation failures. Warn, but do NOT exit non-zero: the
# caller consumes stdout with `while read req; do args+=(-i "$req"); done`, and
# never checks the exit status — so failing here would yield a partial or empty
# -i list, a worse and much less obvious failure than a red annotation.
for path in run_last:
    if path not in seen:
        print(f'::warning::RUN_LAST entry not found in collection: {path}', file=sys.stderr)
for path in run_late:
    if path not in seen:
        # RUN_LATE is the only list whose entries are printed without being matched against
        # a file first, so a typo here would send the CLI an -i it cannot resolve — which
        # aborts the whole run with 0 requests executed.
        print(f'::warning::RUN_LATE entry not found in collection: {path}', file=sys.stderr)
for path in excluded:
    if path not in seen:
        print(f'::warning::EXCLUDED entry not found in collection: {path}', file=sys.stderr)
