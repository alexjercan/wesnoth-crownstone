// Crownstone player site. Every page works without JavaScript; this
// script adds the phone menu, filters, previews, skill tabs, demo switching
// and the home page scroll snap.
import "../styles/site.css";
import { setupFilters } from "./filters.ts";
import { setupItemPreview } from "./item-preview.ts";
import { setupLanding } from "./landing.ts";
import { setupNav } from "./nav.ts";
import { setupPageKeys } from "./page-keys.ts";
import { setupSkills } from "./skills.ts";
import { setupToc } from "./toc.ts";

document.documentElement.classList.add("js");
setupNav();
setupFilters();
setupItemPreview();
setupSkills();
setupPageKeys();
setupToc();
setupLanding();
