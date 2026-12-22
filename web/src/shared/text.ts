// Text helpers shared by the page renderer and the client script.

// Lowercase words without punctuation, so "Duelist's Edge" matches "duelists edge".
export function searchText(...parts: string[]): string {
    return parts
        .join(" ")
        .toLowerCase()
        .replace(/['’]/g, "")
        .replace(/[^a-z0-9%+]+/g, " ")
        .trim();
}

// "A; B. C" -> ["A", "B", "C"]: one effect per line.
export function effectLines(text: string): string[] {
    return text
        .split(/;\s*|\.\s+(?=[A-Z])/)
        .map((part) => part.trim())
        .filter(Boolean);
}

// The item catalog preview data. The page embeds it in #item-data.
export interface ItemPreview {
    slug: string;
    name: string;
    price: number;
    category: string;
    tier: string;
    text: string;
    family: string;
    // Shown under the effects, as on the item page.
    duplicate: string | null;
}
