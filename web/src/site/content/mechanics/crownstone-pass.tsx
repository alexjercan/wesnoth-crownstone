import { PassAtlas } from "../../components/pass-map.tsx";

export const title = "Crownstone Pass";

export function CrownstonePass() {
    return (
        <>
            <p>The standard map. Two armies start in opposite corners. A river runs between them, and two lanes cross it at their own fords. The terrain images are renders of the map in Wesnoth.</p>
            <PassAtlas />
        </>
    );
}
