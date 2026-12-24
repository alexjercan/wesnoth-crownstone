// The build guides on a hero page: when to pick each guide, its item path with
// "if" steps, its skill order and tips. Works without JavaScript.
import { useBuild } from "../context.ts";
import type { GuideFinish, GuideStep } from "../data/guides.ts";
import type { Hero, Item } from "../data/site.ts";
import { Gold, ItemIcon, StockImage } from "./common.tsx";

function Steps({ steps }: { steps: GuideStep<Item>[] }) {
    const { site } = useBuild();
    return (
        <ol class="guide-steps">
            {steps.map((step) =>
                step.kind === "item" ? (
                    <li class="guide-step">
                        <a class="guide-item" href={site.itemUrl(step.item)}>
                            <ItemIcon item={step.item} size={32} />
                            <span>{step.item.name}</span>
                        </a>
                        <Gold amount={step.price} />
                        {step.credit.length > 0 && (
                            <span class="guide-credit">uses {step.credit.map((part) => part.name).join(", ")}</span>
                        )}
                    </li>
                ) : (
                    <li class="guide-if">
                        <p class="guide-branch">
                            <strong>If {step.condition}:</strong>
                        </p>
                        <Steps steps={step.yes} />
                        <p class="guide-branch">
                            <strong>Otherwise:</strong>
                        </p>
                        <Steps steps={step.no} />
                    </li>
                ),
            )}
        </ol>
    );
}

function FinalBuild({ finish }: { finish: GuideFinish<Item> }) {
    const { site } = useBuild();
    if (finish.kind === "if") {
        return (
            <div class="guide-final-branches">
                <p class="guide-branch"><strong>If {finish.condition}</strong></p>
                <FinalBuild finish={finish.yes} />
                <p class="guide-branch"><strong>Otherwise</strong></p>
                <FinalBuild finish={finish.no} />
            </div>
        );
    }
    return (
        <ul class="guide-loadout">
            {finish.items.map((item) => (
                <li>
                    <a class="guide-item" href={site.itemUrl(item)}>
                        <ItemIcon item={item} size={28} class="guide-final-icon" />
                        <span>{item.name}</span>
                    </a>
                </li>
            ))}
        </ul>
    );
}

export function BuildGuides({ hero }: { hero: Hero }) {
    const branches = new Map(hero.branches.map((branch) => [branch.id, branch]));
    return (
        <section class="build-guide parchment" id="build" aria-labelledby="build-title">
            <h2 id="build-title" class="title-engraved">Build guides</h2>
            <p class="guide-intro">
                Pick the guide that fits the matchup. Each "if" step tells you what to buy when you reach it. The Computer Player uses the
                same guides.
            </p>
            <nav class="guide-nav" aria-label={`${hero.name} build guides`}>
                {hero.guides.map((guide) => (
                    <a href={`#guide-${guide.id}`}>{guide.name}</a>
                ))}
            </nav>
            <details class="guide-pick">
                <summary>How the Computer Player picks a guide</summary>
                <ul>
                    {hero.guidePick.map((rule) => (
                        <li>
                            {rule.lead}: {rule.odds.map((odd) => `${odd.guide} ${odd.percent}%`).join(", ")}.
                        </li>
                    ))}
                </ul>
            </details>
            {hero.guides.map((guide) => (
                <article class="guide-card" id={`guide-${guide.id}`} aria-labelledby={`guide-${guide.id}-title`}>
                    <h3 id={`guide-${guide.id}-title`}>{guide.name}</h3>
                    <p class="guide-when">{guide.when}</p>
                    <div class="build-grid">
                        <div class="build-panel">
                            <h4>Item path</h4>
                            <Steps steps={guide.steps} />
                            <div class="guide-final">
                                <h4>Final build</h4>
                                <FinalBuild finish={guide.finish} />
                            </div>
                        </div>
                        <div class="build-panel">
                            <h4>Skill order</h4>
                            <ol class="skill-order">
                                {guide.skills.map((pick, index) => {
                                    const branch = branches.get(pick.branch)!;
                                    // Picks 1-10 in the left column, the rest in the right one.
                                    return (
                                        <li class={index < 10 ? "first" : "second"}>
                                            <a href={`#skill-${branch.id}`} title={branch.title}>
                                                <StockImage path={branch.icon} size={24} />
                                                <span>
                                                    {branch.title} {pick.rank}
                                                </span>
                                            </a>
                                        </li>
                                    );
                                })}
                            </ol>
                        </div>
                    </div>
                    <ul class="guide-tips">
                        {guide.tips.map((tip) => (
                            <li>{tip}</li>
                        ))}
                    </ul>
                </article>
            ))}
        </section>
    );
}
