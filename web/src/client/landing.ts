// Home page: one wheel step moves between the full-height splash and the
// content below it. Phones and reduced motion keep normal scrolling.

// The scroll target for a wheel step, or null to let the browser scroll.
// Down at the top goes to the content. Up inside the splash, or up across
// the content edge, goes back to the top. Scrolling inside the content stays
// normal.
export function landingTarget(scrollY: number, deltaY: number, contentY: number, tolerance = 2): number | null {
    if (deltaY > 0 && scrollY <= tolerance) return contentY;
    if (deltaY >= 0 || scrollY <= tolerance) return null;
    if (scrollY + deltaY <= contentY + tolerance) return 0;
    return null;
}

// Convert wheel delta modes to pixels.
function wheelPixels(event: WheelEvent): number {
    if (event.deltaMode === WheelEvent.DOM_DELTA_LINE) return event.deltaY * 16;
    if (event.deltaMode === WheelEvent.DOM_DELTA_PAGE) return event.deltaY * window.innerHeight;
    return event.deltaY;
}

export function setupLanding(): void {
    const splash = document.querySelector<HTMLElement>(".home-hero");
    const content = document.getElementById("start");
    const header = document.querySelector<HTMLElement>(".site-header");
    if (!splash || !content || !header) return;
    if (!window.matchMedia("(min-width: 901px)").matches) return;
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;

    let target: number | null = null;
    let timer: number | undefined;
    const release = (): void => {
        target = null;
        window.clearTimeout(timer);
    };
    window.addEventListener("scroll", () => {
        if (target !== null && Math.abs(window.scrollY - target) <= 2) release();
    }, { passive: true });

    window.addEventListener("wheel", (event) => {
        // Ignore trackpad momentum while the snap runs.
        if (target !== null) {
            if (event.cancelable) event.preventDefault();
            return;
        }
        const contentY = Math.round(content.getBoundingClientRect().top + window.scrollY - header.offsetHeight);
        const next = landingTarget(window.scrollY, wheelPixels(event), contentY);
        if (next === null || !event.cancelable) return;
        event.preventDefault();
        target = next;
        window.scrollTo({ top: next, behavior: "smooth" });
        // Release if the browser stops the smooth scroll early.
        timer = window.setTimeout(release, 1200);
    }, { passive: false });
}
