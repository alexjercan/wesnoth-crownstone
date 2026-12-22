// Shop items from lua/shop_catalog.lua, exported as JSON by web/scripts/catalog.lua.
import { execFileSync } from "node:child_process";
import path from "node:path";

export interface CatalogEntry {
    id: string;
    name: string;
    category: string;
    price: number;
    fee: number | null;
    // [item id, count]
    ingredients: [string, number][];
    text: string;
    duplicate: string | null;
}

export const CATALOG_PATH = "lua/shop_catalog.lua";

export function loadCatalog(root: string): CatalogEntry[] {
    let output: string;
    try {
        output = execFileSync("lua", [path.join(root, "web/scripts/catalog.lua"), path.join(root, CATALOG_PATH)], {
            encoding: "utf8",
        });
    } catch (error) {
        throw new Error(`Cannot export ${CATALOG_PATH} with lua. Run the build inside nix develop. ${(error as Error).message}`);
    }
    return JSON.parse(output) as CatalogEntry[];
}
