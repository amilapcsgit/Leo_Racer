"""Extract a closed racing line from the archived OpenStreetMap snapshot."""
import heapq
import json
import math
from pathlib import Path
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
STREETS = ("Middle Street", "Church Street", "Pedlar Street", "Hospital Street", "Rampart Street")
osm = ET.parse(HERE / "galle.osm")
points = {
    n.get("id"): complex((float(n.get("lon")) - 80.217) * 110700,
                         (6.027 - float(n.get("lat"))) * 110600)
    for n in osm.findall("node")
}
graphs = {name: {} for name in STREETS}
landmarks = {}
for way in osm.findall("way"):
    tags = {tag.get("k"): tag.get("v") for tag in way.findall("tag")}
    nodes = [node.get("ref") for node in way.findall("nd")]
    name = tags.get("name:en", tags.get("name", ""))
    if name in graphs and "highway" in tags:
        graph = graphs[name]
        for a, b in zip(nodes, nodes[1:]):
            graph.setdefault(a, set()).add(b)
            graph.setdefault(b, set()).add(a)
    for anchor in ("Galle Fort Lighthouse", "Galle Clock Tower", "Meeran Jumma Masjid"):
        if anchor in tags.values():
            ring = nodes[:-1] if nodes[0] == nodes[-1] else nodes
            landmarks[anchor] = sum(points[n] for n in ring) / len(ring)


def shortest(graph, start, end):
    queue = [(0, start, [])]
    visited = set()
    while queue:
        cost, node, path = heapq.heappop(queue)
        if node in visited:
            continue
        visited.add(node)
        if node == end:
            return path + [node]
        for neighbor in sorted(graph[node]):
            heapq.heappush(queue, (cost + abs(points[node] - points[neighbor]), neighbor, path + [node]))
    return []


from itertools import product
junctions = [sorted(graphs[STREETS[i-1]].keys() & graphs[name].keys()) for i, name in enumerate(STREETS)]
candidates = []
for junction in product(*junctions):
    segments = [shortest(graphs[name], junction[i], junction[(i + 1) % len(STREETS)]) for i, name in enumerate(STREETS)]
    if not all(len(segment) > 1 for segment in segments):
        continue
    loop = [node for segment in segments for node in segment[:-1]]
    if len(set(loop)) != len(loop):
        continue
    length = sum(abs(points[a]-points[b]) for a,b in zip(loop,loop[1:]+loop[:1]))
    candidates.append((length, loop))
length, loop = max(candidates)
course = [points[node] for node in loop]
start = (course[0] + course[1]) / 2
course = [start] + course[1:] + course[:1]
output = {"course": [[p.real, p.imag] for p in course],
          "anchors": {k: [p.real,p.imag] for k,p in landmarks.items()}}
(HERE / "course.json").write_text(json.dumps(output, indent=2) + "\n", encoding="utf-8")
print(f"Mapped loop: {length:.0f} m")
