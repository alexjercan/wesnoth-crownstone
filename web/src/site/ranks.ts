// Compact rank text, Dota style. Neighbor ranks that share one sentence and
// differ only in numbers merge into one line: "Recover 10/20/30/40% of
// missing HP". A rank with other text, such as a capstone, keeps its own line.

export interface RankInput {
    description: string;
    minLevel: number | null;
}

export interface RankLine {
    // 1-based rank numbers that this line covers.
    first: number;
    last: number;
    text: string;
    minLevel: number | null;
}

const NUMBER = /[+-]?\d+(?:\.\d+)?/g;

// The sentence with each number replaced. A word right after a number loses
// its plural "s", so "1 bounce" and "2 bounces" match.
function template(text: string): string {
    return text.replace(NUMBER, "#").replace(/# ([\w-]+?)s\b/g, "# $1");
}

// "+10", "+20" -> "+10/20". Equal values show once.
function joinValues(values: string[]): string {
    if (values.every((value) => value === values[0])) return values[0];
    const sign = values[0][0] === "+" || values[0][0] === "-" ? values[0][0] : "";
    const sameSign = sign !== "" && values.every((value) => value[0] === sign);
    return values.map((value, index) => (sameSign && index > 0 ? value.slice(1) : value)).join("/");
}

function merge(texts: string[]): string {
    const numbers = texts.map((text) => text.match(NUMBER) ?? []);
    // Use the wording of the last rank, so plurals read right for the larger values.
    let index = 0;
    return texts[texts.length - 1].replace(NUMBER, () => {
        const values = numbers.map((list) => list[index]);
        index += 1;
        return joinValues(values);
    });
}

export function rankLines(ranks: RankInput[]): RankLine[] {
    const lines: RankLine[] = [];
    let group: number[] = [];
    const flush = () => {
        if (!group.length) return;
        const texts = group.map((i) => ranks[i].description);
        lines.push({
            first: group[0] + 1,
            last: group[group.length - 1] + 1,
            text: group.length > 1 ? merge(texts) : texts[0],
            minLevel: ranks[group[0]].minLevel,
        });
        group = [];
    };
    ranks.forEach((rank, i) => {
        const previous = group.length ? ranks[group[group.length - 1]] : null;
        const fits = previous !== null
            && template(previous.description) === template(rank.description)
            && /\d/.test(rank.description)
            && previous.minLevel === rank.minLevel;
        if (!fits) flush();
        group.push(i);
    });
    flush();
    return lines;
}

// "Rank 5", "Ranks 1-4".
export function rankLabel(line: RankLine): string {
    return line.first === line.last ? `Rank ${line.first}` : `Ranks ${line.first}-${line.last}`;
}
