// A link to a site anchor by id, such as a mechanics section, a hero skill or
// an item. An id with no page renders as plain text.
import type { ComponentChildren } from "preact";
import { useBuild } from "../context.ts";

export function Ref({ to, children }: { to: string; children?: ComponentChildren }) {
    const { site } = useBuild();
    const target = site.links.get(to);
    if (target === undefined) return <>{children}</>;
    return <a href={site.url(target)}>{children}</a>;
}
