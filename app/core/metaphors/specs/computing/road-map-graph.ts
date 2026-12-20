// Morin, Open Data Structures / OpenStax Introduction to Computer Science
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { pi } from "../../sceneKit";
import { graphRun } from "../../../illustrations/animated/structures";
export const path = (cost: number) =>
  graphRun(
    {
      names: ["A", "B", "C", "D"],
      directed: false,
      edges: [
        { from: 0, to: 1, weight: cost },
        { from: 1, to: 2, weight: 1 },
        { from: 0, to: 3, weight: 4 },
        { from: 3, to: 2, weight: 3 },
      ],
    },
    "dijkstra",
    0,
  )!;
export default spec({
  id: "road-map-graph",
  version: 1,
  tier: "E",
  source: "Morin, Open Data Structures / OpenStax Introduction to Computer Science",
  titleKey: "metaphor.road-map-graph.title",
  areas: ["other", "computing"],
  concepts: ["road-map-graph"],
  triggers: {
    pt: ["dijkstra", "caminho mais curto", "percurso em profundidade", "grafo ponderado"],
    en: ["dijkstra", "shortest path", "depth first search", "weighted graph"],
  },
  antiTriggers: { pt: ["árvore de pesquisa", "pesos negativos"], en: ["search tree", "negative weights"] },
  holds: ["Shortest paths"],
  neverFor: ["search tree,negative weights"],
  parts: [
    { id: "marker", labelKey: "metaphor.road-map-graph.marker.thing", standsFor: "Vertex" },
    { id: "roads", labelKey: "metaphor.road-map-graph.roads.thing", standsFor: "Edges" },
  ],
  mapping: [
    {
      thingKey: "metaphor.road-map-graph.marker.thing",
      conceptKey: "metaphor.road-map-graph.marker.concept",
      param: null,
    },
    {
      thingKey: "metaphor.road-map-graph.roads.thing",
      conceptKey: "metaphor.road-map-graph.roads.concept",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Dijkstra requires nonnegative weights.",
      cardKey: "metaphor.road-map-graph.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "Real routing also considers traffic.",
      cardKey: "metaphor.road-map-graph.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "route", shows: "route", sets: ["cost"], seconds: 3 }],
  params: {
    cost: param("dimensionless", "", "cost", 2, 1, 1e30, false),
    distance: param("dimensionless", "", "distance", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ distance: path(v.cost).distances[2] }),
  ...compose((_state, _a, u) => {
    const t = pi * u;
    return [
      p("roads", "graph", 0, 0, 0, 2.04),
      p("marker", "anchor", 1.67 * Math.cos(t), 1.35 * Math.sin(t), 0.27, 0.64),
    ];
  }),
});
