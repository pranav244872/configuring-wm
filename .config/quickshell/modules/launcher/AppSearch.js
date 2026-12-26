// Filter and rank desktop applications only.
// Order: launch frequency desc -> match position asc -> alphabetical.
function filter(entries, query, usage, limit) {
    const needle = String(query || "").trim().toLowerCase();
    const out = [];

    for (let i = 0; i < entries.length; ++i) {
        const entry = entries[i];
        if (!entry || entry.noDisplay || typeof entry.execute !== "function")
            continue;

        const name = entry.name || "";
        const generic = entry.genericName || "";
        if (!name)
            continue;

        let offset = 0;
        if (needle.length > 0) {
            offset = name.toLowerCase().indexOf(needle);
            if (offset < 0 && generic) {
                const gIdx = generic.toLowerCase().indexOf(needle);
                if (gIdx >= 0)
                    offset = 1000 + gIdx; // name matches always beat generic matches
            }
            if (offset < 0)
                continue;
        }

        const key = entry.id || name;
        out.push({
            entry: entry,
            name: name,
            offset: offset,
            count: (usage && usage[key]) ? usage[key] : 0
        });
    }

    out.sort(function(a, b) {
        if (a.count !== b.count) return b.count - a.count;
        if (a.offset !== b.offset) return a.offset - b.offset;
        return a.name.localeCompare(b.name);
    });

    const capped = limit > 0 ? out.slice(0, limit) : out;
    return capped.map(function(item) { return item.entry; });
}
