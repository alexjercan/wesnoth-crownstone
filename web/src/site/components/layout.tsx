// The page shell: head, header navigation, main content and footer.
import type { ComponentChildren } from "preact";
import { ART } from "../config.ts";
import { useBuild } from "../context.ts";

export type NavKey = "home" | "heroes" | "items" | "mechanics" | "none";

const NAV: { key: NavKey; label: string; path: string }[] = [
    { key: "heroes", label: "Heroes", path: "heroes/" },
    { key: "items", label: "Items", path: "items/" },
    { key: "mechanics", label: "Mechanics", path: "mechanics/" },
];

export interface PageMeta {
    title: string;
    description: string;
    bodyClass: string;
    active: NavKey;
}

export function Layout({ meta, children }: { meta: PageMeta; children: ComponentChildren }) {
    const { site, images, assets } = useBuild();
    return (
        <html lang="en">
            <head>
                <meta charset="utf-8" />
                <meta name="viewport" content="width=device-width, initial-scale=1" />
                <title>{meta.title}</title>
                <meta name="description" content={meta.description} />
                <meta name="color-scheme" content="dark" />
                <link rel="preload" href={site.url(assets.font)} as="font" type="font/woff2" crossorigin="" />
                <link rel="stylesheet" href={site.url(assets.style)} />
                <link rel="icon" href={images.stock(ART.favicon)} />
                <script src={site.url(assets.script)} defer></script>
            </head>
            <body class={meta.bodyClass}>
                <a class="skip-link" href="#main">Skip to content</a>
                <header class="site-header">
                    <nav class="site-nav" aria-label="Main">
                        <a class="brand" href={site.url()}>
                            <span class="brand-mark" aria-hidden="true"></span>
                            <span>Crownstone</span>
                        </a>
                        <button type="button" class="nav-toggle" aria-expanded="false" aria-controls="nav-links" hidden>
                            <span class="nav-toggle-bars" aria-hidden="true"></span>
                            <span class="visually-hidden">Menu</span>
                        </button>
                        <ul class="nav-links" id="nav-links">
                            {NAV.map((entry) => (
                                <li>
                                    <a href={site.url(entry.path)} aria-current={entry.key === meta.active ? "page" : undefined}>
                                        {entry.label}
                                    </a>
                                </li>
                            ))}
                        </ul>
                        <a class="play-button" href={site.url("#play")}>How to play</a>
                    </nav>
                </header>
                <main id="main" tabIndex={-1}>
                    {children}
                </main>
                <footer class="site-footer">
                    <p>
                        <span class="footer-title">Crownstone</span> is a MOBA add-on for Battle for Wesnoth 1.18.
                    </p>
                    <p>
                        Not an official Wesnoth project. Art from Battle for Wesnoth under the GNU GPL.{" "}
                        <a href={site.url("credits/")}>Credits and licenses</a>
                    </p>
                </footer>
            </body>
        </html>
    );
}
