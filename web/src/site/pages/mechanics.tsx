// "/mechanics/" and its topic pages, built from the sections in content/mechanics/.
import { LANDSCAPES, MECHANICS_PAGES, mechanicsPath, type MechanicsPage } from "../config.ts";
import { useBuild } from "../context.ts";
import { Layout } from "../components/layout.tsx";
import { MECHANICS_SECTIONS } from "../content/mechanics/index.ts";

export function MechanicsPageView({ page }: { page: MechanicsPage }) {
    const { site, images } = useBuild();
    const sections = page.sections.map((id) => ({ id, ...MECHANICS_SECTIONS[id] }));
    const meta = {
        title: `${page.title} - Crownstone`,
        description: page.summary,
        bodyClass: "page-mechanics",
        active: "mechanics" as const,
    };
    return (
        <Layout meta={meta}>
            <article class="mechanics-page" aria-labelledby="page-title">
                <header class="page-banner" style={`--landscape: url('${images.stock(LANDSCAPES.mechanics)}')`}>
                    <p class="eyebrow">{page.eyebrow}</p>
                    <h1 id="page-title" class="title-gold title-huge">{page.title}</h1>
                    <p class="lede">{page.summary}</p>
                </header>
                <nav class="topic-nav" aria-label="Mechanics topics">
                    <ul role="list">
                        {MECHANICS_PAGES.map((other) => (
                            <li>
                                <a href={site.url(mechanicsPath(other))} aria-current={other === page ? "page" : undefined}>
                                    <strong>{other.navTitle}</strong>
                                    <span>{other.summary}</span>
                                </a>
                            </li>
                        ))}
                    </ul>
                </nav>
                <div class="topic-layout">
                    <nav class="toc" aria-label="On this page">
                        <p class="eyebrow">On this page</p>
                        <ol role="list">
                            {sections.map((section) => (
                                <li><a href={`#${section.id}`}>{section.title}</a></li>
                            ))}
                        </ol>
                    </nav>
                    <div class="topic-body parchment">
                        {sections.map((section) => (
                            <section class="topic-section" id={section.id} aria-labelledby={`${section.id}-title`}>
                                <h2 id={`${section.id}-title`}>{section.title}</h2>
                                <div class="topic-content"><section.Body /></div>
                            </section>
                        ))}
                    </div>
                </div>
            </article>
        </Layout>
    );
}
