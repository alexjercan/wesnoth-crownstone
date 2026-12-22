// Authors and licenses of the stock Wesnoth images, from a trimmed copy of
// Wesnoth's data/core/images copyrights.csv in web/data/wesnoth-credits.csv.
import fs from "node:fs";
import path from "node:path";

export const CREDITS_PATH = "web/data/wesnoth-credits.csv";
const AUTHOR_COLUMN = "Author - Real Name(other name);Real Name(other name);etc";
const PREFIX = "data/core/images/";

export interface Credit {
    file: string;
    author: string;
    license: string;
}

type Row = Record<string, string>;

// RFC 4180 CSV: quoted fields may hold commas, quotes and line breaks.
export function parseCsv(text: string): { header: string[]; rows: Row[] } {
    const records: string[][] = [];
    let record: string[] = [];
    let value = "";
    let quoted = false;
    for (let i = 0; i < text.length; i += 1) {
        const char = text[i];
        if (quoted) {
            if (char === '"' && text[i + 1] === '"') {
                value += '"';
                i += 1;
            } else if (char === '"') {
                quoted = false;
            } else {
                value += char;
            }
        } else if (char === '"') {
            quoted = true;
        } else if (char === ",") {
            record.push(value);
            value = "";
        } else if (char === "\n" || char === "\r") {
            if (char === "\r" && text[i + 1] === "\n") i += 1;
            record.push(value);
            records.push(record);
            record = [];
            value = "";
        } else {
            value += char;
        }
    }
    if (value || record.length) {
        record.push(value);
        records.push(record);
    }
    const [header, ...body] = records;
    return { header, rows: body.map((cells) => Object.fromEntries(header.map((name, index) => [name, cells[index] ?? ""]))) };
}

function quoteCsv(value: string): string {
    return /[",\n\r]/.test(value) ? `"${value.replaceAll('"', '""')}"` : value;
}

// "Jane Doe(jd);Ann" -> "Jane Doe (jd), Ann"
function formatAuthor(raw: string): string {
    return raw.replace(/\(([^)]*)\)/g, " ($1)").replaceAll(";", ", ");
}

export function loadCredits(root: string): Map<string, Credit> {
    const { rows } = parseCsv(fs.readFileSync(path.join(root, CREDITS_PATH), "utf8"));
    const credits = new Map<string, Credit>();
    for (const row of rows) {
        const file = row.File.startsWith(PREFIX) ? row.File.slice(PREFIX.length) : row.File;
        credits.set(file, { file, author: formatAuthor(row[AUTHOR_COLUMN]), license: row.License });
    }
    return credits;
}

// Rewrite web/data/wesnoth-credits.csv with the rows for the given images.
export function refreshCredits(root: string, copyrights: string, images: string[]): void {
    const { header, rows } = parseCsv(fs.readFileSync(copyrights, "utf8"));
    const wanted = new Set(images.map((image) => PREFIX + image));
    const kept = rows.filter((row) => wanted.has(row.File)).sort((a, b) => (a.File < b.File ? -1 : 1));
    const missing = [...wanted].filter((file) => !kept.some((row) => row.File === file));
    if (missing.length) throw new Error("No credit rows for: " + missing.sort().join(", "));
    const lines = [header, ...kept.map((row) => header.map((name) => row[name]))].map((cells) => cells.map(quoteCsv).join(","));
    fs.writeFileSync(path.join(root, CREDITS_PATH), lines.join("\n") + "\n");
}
