// Skill roles, rank demos and diagrams for the hero pages.
// Rank 0 is a clip of the same scene without the skill.
import type { Role } from "../config.ts";

export interface Demo {
    poster: string;
    sources: { src: string; type: string }[];
    width: number;
    height: number;
    title: string;
    summary: string;
}

export interface SkillContent {
    diagram?: string;
    diagramCaption?: string;
    demos?: Record<number, Demo>;
}

export interface HeroContent {
    role: Role;
    skills: Record<string, SkillContent>;
}

export const HERO_CONTENT: Record<string, HeroContent> = {
    "vanguard": {
        role: "tank",
        skills: {
            "sweeping-spear": {
                "diagram": "<svg viewBox=\"22 10 156 138\" role=\"img\" aria-label=\"Vanguard: Sweeping Spear\"><polygon points=\"52.7,87.5 38.0,96.0 23.3,87.5 23.3,70.5 38.0,62.0 52.7,70.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"38.0\" y=\"82\" text-anchor=\"middle\"></text><polygon points=\"68.2,114.5 53.5,123.0 38.8,114.5 38.8,97.5 53.5,89.0 68.2,97.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"53.5\" y=\"109\" text-anchor=\"middle\"></text><polygon points=\"83.7,141.5 69.0,150.0 54.3,141.5 54.3,124.5 69.0,116.0 83.7,124.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"69.0\" y=\"136\" text-anchor=\"middle\"></text><polygon points=\"68.2,60.5 53.5,69.0 38.8,60.5 38.8,43.5 53.5,35.0 68.2,43.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"53.5\" y=\"55\" text-anchor=\"middle\"></text><polygon points=\"83.7,87.5 69.0,96.0 54.3,87.5 54.3,70.5 69.0,62.0 83.7,70.5\" fill=\"#5470a1\" stroke=\"#111c1e\"></polygon><text x=\"69.0\" y=\"82\" text-anchor=\"middle\">+50%</text><polygon points=\"99.2,114.5 84.5,123.0 69.8,114.5 69.8,97.5 84.5,89.0 99.2,97.5\" fill=\"#5470a1\" stroke=\"#111c1e\"></polygon><text x=\"84.5\" y=\"109\" text-anchor=\"middle\">+50%</text><polygon points=\"114.7,141.5 100.0,150.0 85.3,141.5 85.3,124.5 100.0,116.0 114.7,124.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"100.0\" y=\"136\" text-anchor=\"middle\"></text><polygon points=\"83.7,33.5 69.0,42.0 54.3,33.5 54.3,16.5 69.0,8.0 83.7,16.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"69.0\" y=\"28\" text-anchor=\"middle\"></text><polygon points=\"99.2,60.5 84.5,69.0 69.8,60.5 69.8,43.5 84.5,35.0 99.2,43.5\" fill=\"#5470a1\" stroke=\"#111c1e\"></polygon><text x=\"84.5\" y=\"55\" text-anchor=\"middle\">+50%</text><polygon points=\"114.7,87.5 100.0,96.0 85.3,87.5 85.3,70.5 100.0,62.0 114.7,70.5\" fill=\"#3f826c\" stroke=\"#111c1e\"></polygon><text x=\"100.0\" y=\"82\" text-anchor=\"middle\">Hero</text><polygon points=\"130.2,114.5 115.5,123.0 100.8,114.5 100.8,97.5 115.5,89.0 130.2,97.5\" fill=\"#977040\" stroke=\"#111c1e\"></polygon><text x=\"115.5\" y=\"109\" text-anchor=\"middle\">Side</text><polygon points=\"145.7,141.5 131.0,150.0 116.3,141.5 116.3,124.5 131.0,116.0 145.7,124.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"131.0\" y=\"136\" text-anchor=\"middle\"></text><polygon points=\"114.7,33.5 100.0,42.0 85.3,33.5 85.3,16.5 100.0,8.0 114.7,16.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"100.0\" y=\"28\" text-anchor=\"middle\"></text><polygon points=\"130.2,60.5 115.5,69.0 100.8,60.5 100.8,43.5 115.5,35.0 130.2,43.5\" fill=\"#977040\" stroke=\"#111c1e\"></polygon><text x=\"115.5\" y=\"55\" text-anchor=\"middle\">Side</text><polygon points=\"145.7,87.5 131.0,96.0 116.3,87.5 116.3,70.5 131.0,62.0 145.7,70.5\" fill=\"#a05d55\" stroke=\"#111c1e\"></polygon><text x=\"131.0\" y=\"82\" text-anchor=\"middle\">Hit</text><polygon points=\"161.2,114.5 146.5,123.0 131.8,114.5 131.8,97.5 146.5,89.0 161.2,97.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"146.5\" y=\"109\" text-anchor=\"middle\"></text><polygon points=\"145.7,33.5 131.0,42.0 116.3,33.5 116.3,16.5 131.0,8.0 145.7,16.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"131.0\" y=\"28\" text-anchor=\"middle\"></text><polygon points=\"161.2,60.5 146.5,69.0 131.8,60.5 131.8,43.5 146.5,35.0 161.2,43.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"146.5\" y=\"55\" text-anchor=\"middle\"></text><polygon points=\"176.7,87.5 162.0,96.0 147.3,87.5 147.3,70.5 162.0,62.0 176.7,70.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"162.0\" y=\"82\" text-anchor=\"middle\"></text></svg>",
                "diagramCaption": "<strong>Vanguard: Sweeping Spear</strong><br>Two front flank hexes, plus the three remaining adjacent hexes at the capstone.<br>Hero faces right. Hit: primary target. Side: front flank. +50%: Whirlwind only.",
                "demos": {
                    "1": {
                        "poster": "sweeping-spear-rank-1.webp",
                        "sources": [
                            {
                                "src": "sweeping-spear-rank-1.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "sweeping-spear-rank-1.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Sweeping Spear rank 1",
                        "summary": "Each front flank takes 2 HP."
                    }
                }
            },
            "iron-constitution": {},
            "anchor-stance": {
                "demos": {
                    "4": {
                        "poster": "vanguard-anchor-stance-rank-4.webp",
                        "sources": [
                            {
                                "src": "vanguard-anchor-stance-rank-4.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "vanguard-anchor-stance-rank-4.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Anchor Stance rank 4",
                        "summary": "Rank 4 gives +20% physical resistance on attack and defense. The Shieldbearer's mace drops from 11 to 10 damage per strike in both forecasts."
                    }
                }
            },
            "intercept": {},
            "hold-ground": {},
        },
    },
    "archer": {
        role: "attack",
        skills: {
            "chain-arrow": {
                "diagram": "<svg viewBox=\"0 15 164 126\" role=\"img\" aria-labelledby=\"chain-arrow-pattern-title chain-arrow-pattern-desc\">\n              <title id=\"chain-arrow-pattern-title\">Archer: Chain Arrow at rank 2</title>\n              <desc id=\"chain-arrow-pattern-desc\">The Archer shoots A. The arrow bounces to adjacent B and then back to A. The decoy two hexes from A is not hit.</desc>\n              <defs>\n                <polygon id=\"chain-arrow-hex\" points=\"-24,0 -12,-21 12,-21 24,0 12,21 -12,21\"></polygon>\n                <marker id=\"chain-arrow-tip\" viewBox=\"0 0 6 6\" refX=\"5\" refY=\"3\" markerWidth=\"4\" markerHeight=\"4\" orient=\"auto-start-reverse\">\n                  <path d=\"M0 0l6 3-6 3z\" fill=\"#d5ffe9\"></path>\n                </marker>\n              </defs>\n              <g stroke=\"#111c1e\">\n                <use href=\"#chain-arrow-hex\" x=\"24\" y=\"70\" fill=\"#294045\"></use>\n                <use href=\"#chain-arrow-hex\" x=\"60\" y=\"49\" fill=\"#294045\"></use>\n                <use href=\"#chain-arrow-hex\" x=\"60\" y=\"91\" fill=\"#294045\"></use>\n                <use href=\"#chain-arrow-hex\" x=\"96\" y=\"70\" fill=\"#914a32\"></use>\n                <use href=\"#chain-arrow-hex\" x=\"132\" y=\"49\" fill=\"#5470a1\"></use>\n                <use href=\"#chain-arrow-hex\" x=\"96\" y=\"112\" fill=\"#446752\"></use>\n              </g>\n              <g fill=\"none\" stroke=\"#d5ffe9\" stroke-width=\"2\" marker-end=\"url(#chain-arrow-tip)\">\n                <path d=\"M96 105V85\"></path>\n                <path d=\"M103 61L120 51\"></path>\n                <path d=\"M123 57L106 67\"></path>\n              </g>\n              <g text-anchor=\"middle\">\n                <text x=\"24\" y=\"73\">Decoy</text><text x=\"91\" y=\"72\">A</text>\n                <text x=\"136\" y=\"50\">B</text><text x=\"96\" y=\"121\">Archer</text>\n              </g>\n            </svg>",
                "diagramCaption": "Chain Arrow: hit A, bounce to adjacent B, then return to A. The two-hex decoy is out of reach.",
                "demos": {
                    "1": {
                        "poster": "chain-arrow-rank-1.webp",
                        "sources": [
                            {
                                "src": "chain-arrow-rank-1.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "chain-arrow-rank-1.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Chain Arrow rank 1",
                        "summary": "One bounce hits the adjacent enemy for 5 damage, 70% of the 8-damage hit."
                    },
                    "2": {
                        "poster": "chain-arrow-rank-2.webp",
                        "sources": [
                            {
                                "src": "chain-arrow-rank-2.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "chain-arrow-rank-2.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Chain Arrow rank 2",
                        "summary": "Two bounces deal 5, then 3. The second returns to the first target."
                    },
                    "3": {
                        "poster": "chain-arrow-rank-3.webp",
                        "sources": [
                            {
                                "src": "chain-arrow-rank-3.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "chain-arrow-rank-3.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Chain Arrow rank 3",
                        "summary": "Three bounces deal 5, 3 and 2. Each bounce deals 70% of the one before."
                    },
                    "4": {
                        "poster": "chain-arrow-rank-4.webp",
                        "sources": [
                            {
                                "src": "chain-arrow-rank-4.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "chain-arrow-rank-4.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Chain Arrow rank 4",
                        "summary": "Four bounces deal 5, 3, 2 and 1. Each target takes two bounce hits."
                    },
                    "5": {
                        "poster": "chain-arrow-rank-5.webp",
                        "sources": [
                            {
                                "src": "chain-arrow-rank-5.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "chain-arrow-rank-5.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Chain Arrow rank 5",
                        "summary": "Tenfold Volley: Ten bounces alternate between two adjacent enemies. They deal 5, 3, 2, then 1 each. Both survive."
                    }
                }
            },
            "aimed-shot": {
                "demos": {
                    "4": {
                        "poster": "archer-aimed-shot-rank-4.webp",
                        "sources": [
                            {
                                "src": "archer-aimed-shot-rank-4.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "archer-aimed-shot-rank-4.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Aimed Shot rank 4",
                        "summary": "The opening bow chance rises from 50% to 90%. The ranged reply stays at 50%."
                    }
                }
            },
            "woodcraft": {},
            "steady-aim": {},
            "woodland-marksman": {},
        },
    },
    "pyromancer": {
        role: "attack",
        skills: {
            "fireburst": {
                "diagram": "<svg viewBox=\"22 10 156 138\" role=\"img\" aria-label=\"Pyromancer: Fireburst\"><polygon points=\"52.7,87.5 38.0,96.0 23.3,87.5 23.3,70.5 38.0,62.0 52.7,70.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"38.0\" y=\"82\" text-anchor=\"middle\"></text><polygon points=\"68.2,114.5 53.5,123.0 38.8,114.5 38.8,97.5 53.5,89.0 68.2,97.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"53.5\" y=\"109\" text-anchor=\"middle\"></text><polygon points=\"83.7,141.5 69.0,150.0 54.3,141.5 54.3,124.5 69.0,116.0 83.7,124.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"69.0\" y=\"136\" text-anchor=\"middle\"></text><polygon points=\"68.2,60.5 53.5,69.0 38.8,60.5 38.8,43.5 53.5,35.0 68.2,43.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"53.5\" y=\"55\" text-anchor=\"middle\"></text><polygon points=\"83.7,87.5 69.0,96.0 54.3,87.5 54.3,70.5 69.0,62.0 83.7,70.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"69.0\" y=\"82\" text-anchor=\"middle\"></text><polygon points=\"99.2,114.5 84.5,123.0 69.8,114.5 69.8,97.5 84.5,89.0 99.2,97.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"84.5\" y=\"109\" text-anchor=\"middle\"></text><polygon points=\"114.7,141.5 100.0,150.0 85.3,141.5 85.3,124.5 100.0,116.0 114.7,124.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"100.0\" y=\"136\" text-anchor=\"middle\"></text><polygon points=\"83.7,33.5 69.0,42.0 54.3,33.5 54.3,16.5 69.0,8.0 83.7,16.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"69.0\" y=\"28\" text-anchor=\"middle\"></text><polygon points=\"99.2,60.5 84.5,69.0 69.8,60.5 69.8,43.5 84.5,35.0 99.2,43.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"84.5\" y=\"55\" text-anchor=\"middle\"></text><polygon points=\"114.7,87.5 100.0,96.0 85.3,87.5 85.3,70.5 100.0,62.0 114.7,70.5\" fill=\"#3f826c\" stroke=\"#111c1e\"></polygon><text x=\"100.0\" y=\"82\" text-anchor=\"middle\">Hero</text><polygon points=\"130.2,114.5 115.5,123.0 100.8,114.5 100.8,97.5 115.5,89.0 130.2,97.5\" fill=\"#977040\" stroke=\"#111c1e\"></polygon><text x=\"115.5\" y=\"109\" text-anchor=\"middle\">Side</text><polygon points=\"145.7,141.5 131.0,150.0 116.3,141.5 116.3,124.5 131.0,116.0 145.7,124.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"131.0\" y=\"136\" text-anchor=\"middle\"></text><polygon points=\"114.7,33.5 100.0,42.0 85.3,33.5 85.3,16.5 100.0,8.0 114.7,16.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"100.0\" y=\"28\" text-anchor=\"middle\"></text><polygon points=\"130.2,60.5 115.5,69.0 100.8,60.5 100.8,43.5 115.5,35.0 130.2,43.5\" fill=\"#977040\" stroke=\"#111c1e\"></polygon><text x=\"115.5\" y=\"55\" text-anchor=\"middle\">Side</text><polygon points=\"145.7,87.5 131.0,96.0 116.3,87.5 116.3,70.5 131.0,62.0 145.7,70.5\" fill=\"#a05d55\" stroke=\"#111c1e\"></polygon><text x=\"131.0\" y=\"82\" text-anchor=\"middle\">Hit</text><polygon points=\"161.2,114.5 146.5,123.0 131.8,114.5 131.8,97.5 146.5,89.0 161.2,97.5\" fill=\"#977040\" stroke=\"#111c1e\"></polygon><text x=\"146.5\" y=\"109\" text-anchor=\"middle\">Side</text><polygon points=\"145.7,33.5 131.0,42.0 116.3,33.5 116.3,16.5 131.0,8.0 145.7,16.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"131.0\" y=\"28\" text-anchor=\"middle\"></text><polygon points=\"161.2,60.5 146.5,69.0 131.8,60.5 131.8,43.5 146.5,35.0 161.2,43.5\" fill=\"#977040\" stroke=\"#111c1e\"></polygon><text x=\"146.5\" y=\"55\" text-anchor=\"middle\">Side</text><polygon points=\"176.7,87.5 162.0,96.0 147.3,87.5 147.3,70.5 162.0,62.0 176.7,70.5\" fill=\"#977040\" stroke=\"#111c1e\"></polygon><text x=\"162.0\" y=\"82\" text-anchor=\"middle\">Side</text></svg>",
                "diagramCaption": "<strong>Pyromancer: Fireburst</strong><br>Up to five secondary enemies adjacent to the primary target, not centered on the caster.<br>Hero faces right. Hit: primary target. Side: splash around the primary target."
            },
            "ember-brand": {},
            "flame-mastery": {},
            "searing-heat": {},
            "spellshield": {
                "demos": {
                    "4": {
                        "poster": "spellshield-rank-4.webp",
                        "sources": [
                            {
                                "src": "spellshield-rank-4.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "spellshield-rank-4.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Spellshield rank 4",
                        "summary": "Spellshield reduces the incoming fireball from 6 to 4 damage per strike. The bow still deals 8."
                    }
                }
            },
        },
    },
    "shieldbearer": {
        role: "tank",
        skills: {
            "aftershock": {
                "demos": {
                    "1": {
                        "poster": "aftershock-rank-1.webp",
                        "sources": [
                            {
                                "src": "aftershock-rank-1.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "aftershock-rank-1.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Aftershock rank 1",
                        "summary": "Each ring 1 creep takes 3 damage. Rings 2 and 3 are unchanged."
                    },
                    "2": {
                        "poster": "aftershock-rank-2.webp",
                        "sources": [
                            {
                                "src": "aftershock-rank-2.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "aftershock-rank-2.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Aftershock rank 2",
                        "summary": "Each ring 1 creep takes 5 damage. Rings 2 and 3 are unchanged."
                    },
                    "3": {
                        "poster": "aftershock-rank-3.webp",
                        "sources": [
                            {
                                "src": "aftershock-rank-3.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "aftershock-rank-3.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Aftershock rank 3",
                        "summary": "Ring 1 takes 5 damage per creep. Ring 2 takes 3 damage. Ring 3 is unchanged."
                    },
                    "4": {
                        "poster": "aftershock-rank-4.webp",
                        "sources": [
                            {
                                "src": "aftershock-rank-4.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "aftershock-rank-4.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Aftershock rank 4",
                        "summary": "Rings 1, 2, and 3 take 5, 3, and 1 damage per creep."
                    },
                    "5": {
                        "poster": "aftershock-rank-5.webp",
                        "sources": [
                            {
                                "src": "aftershock-rank-5.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "aftershock-rank-5.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Aftershock rank 5",
                        "summary": "Earthshatter deals 10, 5, and 3 damage per creep in rings 1, 2, and 3."
                    }
                }
            },
            "guard-aura": {
                "demos": {
                    "4": {
                        "poster": "shieldbearer-guard-aura-rank-4.webp",
                        "sources": [
                            {
                                "src": "shieldbearer-guard-aura-rank-4.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "shieldbearer-guard-aura-rank-4.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Guard Aura rank 4",
                        "summary": "Guard Aura gives adjacent allied heroes and creeps 20 percentage points of blade, pierce, and impact resistance. Select the Shieldbearer to see its range. In this forecast, incoming spear damage falls from 8 to 6 per strike."
                    }
                }
            },
            "shock": {},
            "shield-lock": {},
            "fortitude": {},
        },
    },
    "duelist": {
        role: "attack",
        skills: {
            "critical-strike": {},
            "blade-mastery": {},
            "ghost-step": {},
            "evasion": {
                "demos": {
                    "4": {
                        "poster": "duelist-evasion-rank-4.webp",
                        "sources": [
                            {
                                "src": "duelist-evasion-rank-4.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "duelist-evasion-rank-4.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Evasion rank 4",
                        "summary": "Rank 4 raises the Duelist's flat defense from 40% to 70%. The incoming javelin chance falls from 60% to 30%."
                    }
                }
            },
            "parry": {},
        },
    },
    "rider": {
        role: "attack",
        skills: {
            "momentum": {},
            "recon": {
                "demos": {
                    "0": {
                        "poster": "rider-recon-rank-0.webp",
                        "sources": [
                            {
                                "src": "rider-recon-rank-0.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "rider-recon-rank-0.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "No Recon (rank 0 control)",
                        "summary": "The creep at the edge of daylight vision disappears at first watch."
                    },
                    "1": {
                        "poster": "rider-recon-rank-1.webp",
                        "sources": [
                            {
                                "src": "rider-recon-rank-1.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "rider-recon-rank-1.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Recon rank 1",
                        "summary": "The same creep stays visible at first watch without moving the Rider."
                    }
                }
            },
            "lance-charge": {},
            "trailblazer": {
                "demos": {
                    "0": {
                        "poster": "rider-trailblazer-rank-0.webp",
                        "sources": [
                            {
                                "src": "rider-trailblazer-rank-0.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "rider-trailblazer-rank-0.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "No Trailblazer (rank 0 control)",
                        "summary": "Crossing forest and swamp costs all 7 moves."
                    },
                    "4": {
                        "poster": "rider-trailblazer-rank-4.webp",
                        "sources": [
                            {
                                "src": "rider-trailblazer-rank-4.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "rider-trailblazer-rank-4.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Trailblazer rank 4",
                        "summary": "The same forest and swamp path costs 1 move per hex, so 5 moves remain."
                    }
                }
            },
            "second-wind": {},
        },
    },
    "javelineer": {
        role: "attack",
        skills: {
            "javelin-fan": {
                "diagram": "<svg viewBox=\"22 10 156 138\" role=\"img\" aria-label=\"Javelineer: Javelin Fan\"><polygon points=\"52.7,87.5 38.0,96.0 23.3,87.5 23.3,70.5 38.0,62.0 52.7,70.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"38.0\" y=\"82\" text-anchor=\"middle\"></text><polygon points=\"68.2,114.5 53.5,123.0 38.8,114.5 38.8,97.5 53.5,89.0 68.2,97.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"53.5\" y=\"109\" text-anchor=\"middle\"></text><polygon points=\"83.7,141.5 69.0,150.0 54.3,141.5 54.3,124.5 69.0,116.0 83.7,124.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"69.0\" y=\"136\" text-anchor=\"middle\"></text><polygon points=\"68.2,60.5 53.5,69.0 38.8,60.5 38.8,43.5 53.5,35.0 68.2,43.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"53.5\" y=\"55\" text-anchor=\"middle\"></text><polygon points=\"83.7,87.5 69.0,96.0 54.3,87.5 54.3,70.5 69.0,62.0 83.7,70.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"69.0\" y=\"82\" text-anchor=\"middle\"></text><polygon points=\"99.2,114.5 84.5,123.0 69.8,114.5 69.8,97.5 84.5,89.0 99.2,97.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"84.5\" y=\"109\" text-anchor=\"middle\"></text><polygon points=\"114.7,141.5 100.0,150.0 85.3,141.5 85.3,124.5 100.0,116.0 114.7,124.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"100.0\" y=\"136\" text-anchor=\"middle\"></text><polygon points=\"83.7,33.5 69.0,42.0 54.3,33.5 54.3,16.5 69.0,8.0 83.7,16.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"69.0\" y=\"28\" text-anchor=\"middle\"></text><polygon points=\"99.2,60.5 84.5,69.0 69.8,60.5 69.8,43.5 84.5,35.0 99.2,43.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"84.5\" y=\"55\" text-anchor=\"middle\"></text><polygon points=\"114.7,87.5 100.0,96.0 85.3,87.5 85.3,70.5 100.0,62.0 114.7,70.5\" fill=\"#3f826c\" stroke=\"#111c1e\"></polygon><text x=\"100.0\" y=\"82\" text-anchor=\"middle\">Hero</text><polygon points=\"130.2,114.5 115.5,123.0 100.8,114.5 100.8,97.5 115.5,89.0 130.2,97.5\" fill=\"#977040\" stroke=\"#111c1e\"></polygon><text x=\"115.5\" y=\"109\" text-anchor=\"middle\">Side</text><polygon points=\"145.7,141.5 131.0,150.0 116.3,141.5 116.3,124.5 131.0,116.0 145.7,124.5\" fill=\"#5470a1\" stroke=\"#111c1e\"></polygon><text x=\"131.0\" y=\"136\" text-anchor=\"middle\">+50%</text><polygon points=\"114.7,33.5 100.0,42.0 85.3,33.5 85.3,16.5 100.0,8.0 114.7,16.5\" fill=\"#294045\" stroke=\"#111c1e\"></polygon><text x=\"100.0\" y=\"28\" text-anchor=\"middle\"></text><polygon points=\"130.2,60.5 115.5,69.0 100.8,60.5 100.8,43.5 115.5,35.0 130.2,43.5\" fill=\"#977040\" stroke=\"#111c1e\"></polygon><text x=\"115.5\" y=\"55\" text-anchor=\"middle\">Side</text><polygon points=\"145.7,87.5 131.0,96.0 116.3,87.5 116.3,70.5 131.0,62.0 145.7,70.5\" fill=\"#a05d55\" stroke=\"#111c1e\"></polygon><text x=\"131.0\" y=\"82\" text-anchor=\"middle\">Hit</text><polygon points=\"161.2,114.5 146.5,123.0 131.8,114.5 131.8,97.5 146.5,89.0 161.2,97.5\" fill=\"#5470a1\" stroke=\"#111c1e\"></polygon><text x=\"146.5\" y=\"109\" text-anchor=\"middle\">+50%</text><polygon points=\"145.7,33.5 131.0,42.0 116.3,33.5 116.3,16.5 131.0,8.0 145.7,16.5\" fill=\"#5470a1\" stroke=\"#111c1e\"></polygon><text x=\"131.0\" y=\"28\" text-anchor=\"middle\">+50%</text><polygon points=\"161.2,60.5 146.5,69.0 131.8,60.5 131.8,43.5 146.5,35.0 161.2,43.5\" fill=\"#5470a1\" stroke=\"#111c1e\"></polygon><text x=\"146.5\" y=\"55\" text-anchor=\"middle\">+50%</text><polygon points=\"176.7,87.5 162.0,96.0 147.3,87.5 147.3,70.5 162.0,62.0 176.7,70.5\" fill=\"#5470a1\" stroke=\"#111c1e\"></polygon><text x=\"162.0\" y=\"82\" text-anchor=\"middle\">+50%</text></svg>",
                "diagramCaption": "<strong>Javelineer: Javelin Fan</strong><br>Two front flank hexes, plus five forward hexes in ring two.<br>Hero faces right. Hit: primary target. Side: front flank. +50%: Barrage only."
            },
            "kite": {},
            "javelin-mastery": {},
            "field-armor": {},
            "pinpoint-throw": {
                "demos": {
                    "4": {
                        "poster": "javelineer-pinpoint-throw-rank-4.webp",
                        "sources": [
                            {
                                "src": "javelineer-pinpoint-throw-rank-4.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "javelineer-pinpoint-throw-rank-4.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Pinpoint Throw rank 4",
                        "summary": "Without Pinpoint Throw, the javelin has 50% hit chance. At rank 4, the same throw has 70%."
                    }
                }
            },
        },
    },
    "general": {
        role: "support",
        skills: {
            "leadership": {},
            "formation": {
                "demos": {
                    "4": {
                        "poster": "formation-rank-4.webp",
                        "sources": [
                            {
                                "src": "formation-rank-4.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "formation-rank-4.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Formation rank 4",
                        "summary": "The General steps adjacent to the defending Vanguard. The same incoming frost attack drops from 11 to 9 cold damage per strike."
                    }
                }
            },
            "good-fortune": {
                "demos": {
                    "4": {
                        "poster": "good-fortune-rank-4.webp",
                        "sources": [
                            {
                                "src": "good-fortune-rank-4.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "good-fortune-rank-4.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Good Fortune rank 4",
                        "summary": "The General steps adjacent to the Vanguard. The same spear attack goes from 60% to 80% hit chance."
                    }
                }
            },
            "grand-rally": {},
            "reserve-orders": {},
        },
    },
    "frostcaller": {
        role: "support",
        skills: {
            "winter-dread": {},
            "frost-mend": {},
            "rime-armor": {
                "demos": {
                    "4": {
                        "poster": "frostcaller-rime-armor-rank-4.webp",
                        "sources": [
                            {
                                "src": "frostcaller-rime-armor-rank-4.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "frostcaller-rime-armor-rank-4.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Rime Armor rank 4",
                        "summary": "When the Frostcaller moves adjacent to the Duelist, the forecast drops from 10 to 8 incoming impact damage per strike."
                    }
                }
            },
            "frozen-crossing": {},
            "cold-snap": {},
        },
    },
    "lightkeeper": {
        role: "support",
        skills: {
            "blinding-light": {},
            "radiant-mend": {},
            "guiding-light": {
                "demos": {
                    "4": {
                        "poster": "guiding-light-rank-4.webp",
                        "sources": [
                            {
                                "src": "guiding-light-rank-4.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "guiding-light-rank-4.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Guiding Light rank 4",
                        "summary": "A Lightkeeper hit marks the Vanguard. The allied Archer's hit chance rises from 60% to 80%, and the mark stays after the Archer misses."
                    }
                }
            },
            "beacon": {
                "demos": {
                    "4": {
                        "poster": "beacon-rank-4.webp",
                        "sources": [
                            {
                                "src": "beacon-rank-4.mp4",
                                "type": "video/mp4"
                            },
                            {
                                "src": "beacon-rank-4.webm",
                                "type": "video/webm"
                            }
                        ],
                        "width": 1024,
                        "height": 640,
                        "title": "Beacon rank 4",
                        "summary": "The forecast shows 12 cold damage per strike against the Pyromancer with the Lightkeeper adjacent, compared with 14 after the Lightkeeper moves one hex farther away."
                    }
                }
            },
            "blessed-march": {},
        },
    },
};
