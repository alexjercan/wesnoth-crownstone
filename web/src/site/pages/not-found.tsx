// "/404.html": the page that static hosts show for unknown paths.
import { ART } from "../config.ts";
import { useBuild } from "../context.ts";
import { StockImage } from "../components/common.tsx";
import { Layout } from "../components/layout.tsx";

export function NotFoundPage() {
    const site = useBuild().site;
    const meta = {
        title: "Page not found - Crownstone",
        description: "This page does not exist.",
        bodyClass: "page-404",
        active: "none" as const,
    };
    return (
        <Layout meta={meta}>
            <section class="not-found parchment">
                <StockImage path={ART.lost} size={72} />
                <h1 class="title-engraved">Lost in the fog</h1>
                <p>This page does not exist. It may have moved, or the link is wrong.</p>
                <p>
                    <a class="button" href={site.url()}>Back to Crownstone</a>
                </p>
            </section>
        </Layout>
    );
}
