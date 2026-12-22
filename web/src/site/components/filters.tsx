// The filter bar of the hero roster and the item catalog. It stays hidden
// until the client script runs, because it does nothing without it.
import { StockImage } from "./common.tsx";

export { searchText } from "../../shared/text.ts";

export interface FilterOption {
    value: string;
    label: string;
    icon?: string;
}

export interface FilterGroup {
    name: string;
    legend: string;
    options: FilterOption[];
}

interface FilterBarProps {
    kind: "heroes" | "items";
    groups: FilterGroup[];
    placeholder: string;
}

export function FilterBar({ kind, groups, placeholder }: FilterBarProps) {
    return (
        <>
            <form class="filter-bar" role="search" aria-label={`Filter ${kind}`} data-filter-form={kind} hidden>
                <span class="filter-title">Filter {kind}</span>
                {groups.map((group) => (
                    <fieldset class="filter-group">
                        <legend>{group.legend}</legend>
                        {group.options.map((option) => (
                            <button
                                type="button"
                                class="filter-toggle"
                                data-filter={group.name}
                                data-value={option.value}
                                aria-pressed="false"
                                title={option.icon ? option.label : undefined}
                            >
                                {option.icon && <StockImage path={option.icon} size={24} />}
                                <span>{option.label}</span>
                            </button>
                        ))}
                    </fieldset>
                ))}
                <label class="search">
                    <span class="visually-hidden">Search {kind}</span>
                    <input type="search" name="q" placeholder={placeholder} autocomplete="off" spellcheck={false} />
                </label>
                <button type="reset" class="filter-clear" data-filter-clear hidden>
                    Clear filters
                </button>
            </form>
            <p class="filter-status" role="status" aria-live="polite" data-filter-status></p>
        </>
    );
}
