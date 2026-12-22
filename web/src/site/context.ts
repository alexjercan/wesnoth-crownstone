// Build-time data that every component can read.
import { createContext } from "preact";
import { useContext } from "preact/hooks";
import type { ImageRegistry } from "./data/images.ts";
import type { Site } from "./data/site.ts";

export interface Assets {
    script: string;
    style: string;
    font: string;
}

export interface Build {
    site: Site;
    images: ImageRegistry;
    assets: Assets;
}

export const BuildContext = createContext<Build | null>(null);

export function useBuild(): Build {
    const build = useContext(BuildContext);
    if (!build) throw new Error("Render pages inside BuildContext");
    return build;
}
