// "/credits/": licenses of the site, the Wesnoth art and the fonts.
import { useBuild } from "../context.ts";
import type { Credit } from "../data/credits.ts";
import { Layout } from "../components/layout.tsx";

export function CreditsPage({ credits }: { credits: Credit[] }) {
    const site = useBuild().site;
    const meta = {
        title: "Credits - Crownstone",
        description: "Asset sources, licenses and credits.",
        bodyClass: "page-credits",
        active: "none" as const,
    };
    return (
        <Layout meta={meta}>
            <article class="credits-page parchment" aria-labelledby="credits-title">
                <h1 id="credits-title" class="title-engraved">Credits and licenses</h1>
                <h2>Crownstone</h2>
                <p>
                    The site text, layout, scripts and item icons are part of Crownstone under the MIT License. The
                    gameplay demos are recorded in Battle for Wesnoth and show Wesnoth art under the GNU GPL.
                </p>
                <h2>Battle for Wesnoth art</h2>
                <p>
                    Portraits, unit sprites, icons and landscapes come from Battle for Wesnoth 1.18 under the GNU General
                    Public License, version 2 or later. The Crownstone Pass map images are Wesnoth renders of the map, with Wesnoth
                    terrain art. The source is at{" "}
                    <a href="https://github.com/wesnoth/wesnoth">github.com/wesnoth/wesnoth</a>. Authors are from Wesnoth's{" "}
                    <code>copyrights.csv</code>.
                </p>
                <div class="scroll" tabIndex={0} role="region" aria-labelledby="art-caption">
                    <table>
                        <caption id="art-caption">Wesnoth images on this site</caption>
                        <thead>
                            <tr>
                                <th scope="col">File</th>
                                <th scope="col">Author</th>
                                <th scope="col">License</th>
                            </tr>
                        </thead>
                        <tbody>
                            {credits.map((credit) => (
                                <tr>
                                    <th scope="row"><code>{credit.file}</code></th>
                                    <td>{credit.author}</td>
                                    <td>{credit.license}</td>
                                </tr>
                            ))}
                        </tbody>
                    </table>
                </div>
                <h2>Fonts</h2>
                <ul>
                    <li>
                        <strong>Montaga</strong> by Alejandra Rodriguez, SIL Open Font License 1.1 (
                        <a href={site.url("assets/fonts/Montaga-OFL.txt")}>license</a>). Wesnoth.org uses it for headings.
                    </li>
                    <li>
                        <strong>Open Sans</strong> by the Open Sans Project Authors, SIL Open Font License 1.1 (
                        <a href={site.url("assets/fonts/OpenSans-OFL.txt")}>license</a>).
                    </li>
                </ul>
                <h2>Design</h2>
                <p>The colors follow the Wesnoth in-game interface and the Wesmere website theme. The layout is original.</p>
            </article>
        </Layout>
    );
}
