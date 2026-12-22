// Images the pages use. Each lookup registers the file, and the build copies
// every registered file into dist/.
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";

export function wesnothDataPath(explicit?: string): string {
    if (explicit) return explicit;
    let output: string;
    try {
        output = execFileSync("wesnoth", ["--data-path"], { encoding: "utf8" });
    } catch (error) {
        throw new Error(`Cannot find the Wesnoth data directory. Run inside nix develop or pass --env wesnothData=DIR. ${(error as Error).message}`);
    }
    return output.trim().split("\n").at(-1)!.trim();
}

export interface CopiedImage {
    source: string;
    // True for stock Wesnoth art, which needs a credit row.
    stock: boolean;
}

export class ImageRegistry {
    readonly root: string;
    readonly wesnoth: string;
    readonly base: string;
    // Site path ("assets/img/attacks/bow.png") -> source file.
    readonly copies = new Map<string, CopiedImage>();

    constructor(root: string, wesnoth: string, base: string) {
        this.root = root;
        this.wesnoth = wesnoth;
        this.base = base;
    }

    // A Wesnoth image path ("attacks/bow.png"). Add-on images win over stock ones.
    has(relative: string): boolean {
        return this.find(relative) !== null;
    }

    stock(relative: string): string {
        const found = this.find(relative);
        if (!found) throw new Error(`Missing image: ${relative}`);
        const target = "assets/img/" + relative;
        this.copies.set(target, found);
        return this.base + target;
    }

    item(id: string, slug: string): string {
        const source = path.join(this.root, "images/items", `${id}.png`);
        if (!fs.existsSync(source)) throw new Error(`Missing item icon: images/items/${id}.png`);
        const target = `assets/items/${slug}.png`;
        this.copies.set(target, { source, stock: false });
        return this.base + target;
    }

    // A project file, such as a map render: "web/src/site/content/pass-map/jungle.webp".
    local(relative: string, target: string): string {
        const source = path.join(this.root, relative);
        if (!fs.existsSync(source)) throw new Error(`Missing image: ${relative}`);
        this.copies.set(target, { source, stock: false });
        return this.base + target;
    }

    private find(relative: string): CopiedImage | null {
        const local = path.join(this.root, "images", relative);
        if (fs.existsSync(local)) return { source: local, stock: false };
        const stock = path.join(this.wesnoth, "data/core/images", relative);
        if (fs.existsSync(stock)) return { source: stock, stock: true };
        return null;
    }
}
