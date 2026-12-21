import type { BeatScene } from "./types";
// action/part/from/to, in speaking order. A break is part of the score, not
// interchangeable with a different warning from the same catalogue entry.
const scripts: Record<string, string> = {
  "zoom-lens-tangent": "bound-3 zoom/lens/0/.13 zoom/curve/.13/.4 zoom/line/.4/.87 secant/curve/0/.35 zoom/line/.87/1",
  "speedometer-odometer":
    "bound-1 drive/dial/0/.1 drive/road/.1/.36 drive/length/.36/.84 drive/dial/.84/.92 drive/length/.92/1",
  "car-prediction-taylor":
    "bound-1 predict/car/0/.12 predict/arrow/.12/.34 predict/track/.34/.72 predict/track/.72/.9 predict/arrow/.9/1",
  "bucket-rate":
    "no-negative-level fill/tap/0/.12 fill/drain/.12/.34 fill/bucket/.34/.72 fill/levelMark/.72/.86 fill/bucket/.86/1",
  "water-circuit":
    "cut-wire open/pump/0/.28 open/narrow1/.28/.73 addParallel/narrow2/.3/1 cutPipe/pipe/0/1 toCircuit/flowMeter/0/1",
  "balloons-vsepr":
    "contact-vs-charge inflate/knot/0/.32 inflate/balloon1/.32/.84 addLonePair/loneBalloon1/0/1 showAngle/angleArc/0/1 morphToMolecule/molecule/0/1",
  "balance-scale":
    "bound-2 balance/scale/0/.38 balance/bag/.38/1 subtract/weights/0/.73 subtract/scale/.73/1 toEquation/bag/0/1",
  "spring-mass":
    "bound-1 release/mass/0/.16 release/coil/.16/.64 heavier/mass/0/1 release/coil/.32/.8 release/bench/.8/1",
  "market-stalls":
    "bound-1 adjust/stall/0/.22 adjust/buyers/.22/.52 adjust/stall/.52/1 demand/buyers/0/1 adjust/stall/.7/1",
  "ice-skaters-push": "bound-1 push/left/0/.14 push/right/.14/.34 push/left/.34/.67 push/ice/.67/.82 push/right/.82/1",
  "energy-stairs":
    "no-climbing emit/energyAxis/0/.12 emit/electron/.12/.36 emit/photon/.36/.69 emit/energyAxis/.69/.84 emit/photon/.84/1",
  "recycling-rock-cycle":
    "bound-2 cycle/stone/0/.15 cycle/bins/.15/.34 cycle/stone/.34/.68 cycle/route/.68/.84 cycle/bins/.84/1",
  "recipe-photocopy-protein":
    "bound-2 read/library/0/.15 read/copy/.15/.34 read/cook/.34/.68 read/chain/.68/.84 read/chain/.84/1",
  "two-pumps-circulation":
    "bound-1 circulate/heart/0/.15 circulate/lungs/.15/.34 circulate/body/.34/.68 circulate/body/.68/.84 circulate/heart/.84/1",
  "ball-landscape":
    "rolling-energy release/puck/0/.15 release/heightBar/.15/.34 release/speedBar/.34/.68 release/landscape/.68/.84 release/speedBar/.84/1",
  "dance-couples-equilibrium":
    "bound-2 exchange/solo/0/.15 exchange/pairs/.15/.34 exchange/solo/.34/.68 exchange/floor/.68/.84 exchange/pairs/.84/1",
  "marching-band-refraction":
    "bound-2 cross/row/0/.15 cross/road/.15/.34 cross/sand/.34/.68 cross/row/.68/.84 cross/row/.84/1",
  "half-cake-series":
    "bound-2 halve/slice/0/.15 halve/cake/.15/.34 halve/plate/.34/.68 halve/slice/.68/.84 halve/plate/.84/1",
  "turntable-zoom-complex":
    "bound-1 raisePower/arm/0/.15 raisePower/turntable/.15/.34 raisePower/arm/.34/.68 raisePower/turntable/.68/.84 raisePower/arm/.84/1",
  "rope-wave":
    "bound-2 travel/rope/0/.16 travel/crest/.16/.35 travel/travel/.35/.67 travel/rope/.67/1 toGraph/crest/0/1",
  "particle-box-gas":
    "bound-2 compress/box/0/.16 compress/gas/.16/.35 compress/piston/.35/.67 compress/gas/.67/1 toGraph/piston/0/1",
  "coin-flip-decay": "bound-2 toss/tray/0/.16 toss/coins/.16/.35 toss/coins/.35/.67 toss/coins/.67/.84 toss/tray/.84/1",
  "vending-machine-photoelectric":
    "bound-2 insert/token/0/.18 insert/token/.18/.51 insert/sweet/.51/.75 insert/machine/.75/.9 insert/sweet/.9/1",
  "two-balls-drop":
    "bound-1 launch/moving/0/.16 launch/still/.16/.35 launch/moving/.35/.67 launch/moving/.67/.84 launch/ground/.84/1",
  "ball-on-string": "bound-1 cut/ball/0/.18 cut/cord/.18/.45 cut/centre/.45/.69 cut/ball/.69/.78 cut/ball/.78/1",
  "gears-transformer":
    "bound-2 turn/drive/0/.16 turn/driven/.16/.35 turn/driven/.35/.67 turn/drive/.67/.84 turn/driven/.84/1",
  "dodgem-collisions":
    "bound-1 collide/cart/0/.13 collide/cart/.13/.3 collide/arena/.3/.49 collide/cart/.49/.69 collide/cart/.69/1",
  "egg-carton-mole": "bound-1 pack/pack/0/.16 pack/eggs/.16/.35 pack/eggs/.35/.67 pack/pack/.67/.84 pack/scale/.84/1",
  "sandwich-limiting":
    "bound-1 assemble/bread/0/.16 assemble/filling/.16/.35 assemble/bench/.35/.67 assemble/bread/.67/1 leftover/bread/0/1",
  "sponge-buffer":
    "bound-2 absorb/acid/0/.16 absorb/sponge/.16/.35 absorb/sponge/.35/.67 absorb/acid/.67/.84 absorb/sponge/.84/1",
  "mountain-pass-activation":
    "bound-1 catalyse/runner/0/.18 catalyse/ridge/.18/.4 catalyse/tunnel/.4/.61 catalyse/runner/.61/.8 catalyse/end/.8/1",
  "hand-off-redox":
    "bound-1 transfer/donor/0/.16 transfer/electron/.16/.35 transfer/electron/.35/.67 transfer/rail/.67/.84 transfer/acceptor/.84/1",
  "orbital-hotel":
    "bound-2 fill/rooms/0/.16 fill/guests/.16/.35 fill/guests/.35/.67 fill/rooms/.67/.84 fill/guests/.84/1",
  "duck-doppler": "bound-2 swim/duck/0/.16 swim/front/.16/.35 swim/front/.35/.67 swim/duck/.67/.84 swim/front/.84/1",
  "spinning-skater":
    "bound-1 pullIn/body/0/.16 pullIn/arms/.16/.35 pullIn/arms/.35/.67 pullIn/body/.67/.84 pullIn/body/.84/1",
  "bus-brake-inertia":
    "bound-1 brake/bus/0/.19 brake/bus/.19/.4 brake/rider/.4/.59 brake/bus/.59/.71 brake/rider/.71/1",
  "piston-ac":
    "bound-1 oscillate/piston/0/.16 oscillate/pipe/.16/.35 oscillate/neck/.35/.67 oscillate/pipe/.67/.84 oscillate/piston/.84/1",
  "flywheel-inductor":
    "bound-1 spinUp/rotor/0/.16 spinUp/torque/.16/.35 spinUp/rotor/.35/.67 spinUp/axis/.67/.84 spinUp/rotor/.84/1",
  "dance-floor-heat":
    "bound-2 heat/crowd/0/.16 heat/crowd/.16/.35 heat/floor/.35/.67 heat/crowd/.67/.84 heat/floor/.84/1",
  "magnets-bonds":
    "bound-1 separate/lattice/0/.16 separate/weak/.16/.35 separate/weak/.35/.67 separate/lattice/.67/.84 separate/weak/.84/1",
  "full-bus-saturation":
    "bound-2 exchange/bus/0/.16 exchange/passengers/.16/.35 exchange/outside/.35/.67 exchange/bus/.67/.84 exchange/outside/.84/1",
  "doubling-jar":
    "bound-1 double/colony/0/.16 double/jar/.16/.35 double/colony/.35/.67 double/jar/.67/.84 double/colony/.84/1",
  "galton-board": "bound-1 drop/bead/0/.16 drop/pegs/.16/.35 drop/bead/.35/.67 drop/pegs/.67/.84 drop/bins/.84/1",
  "marble-bag": "bound-1 draw/bag/0/.16 draw/draw/.16/.35 draw/draw/.35/.67 draw/rest/.67/.84 draw/rest/.84/1",
  "function-machine":
    "bound-1 compose/input/0/.22 compose/machine/.22/.48 compose/output/.48/.67 compose/machine/.67/.83 compose/output/.83/1",
  "door-walker-limit":
    "bound-1 approach/door/0/.16 approach/walker/.16/.35 approach/walker/.35/.67 approach/door/.67/.84 approach/door/.84/1",
  "stairs-slope":
    "bound-2 measure/steps/0/.17 measure/rise/.17/.4 measure/run/.4/.69 measure/steps/.69/.83 measure/steps/.83/1",
  "bread-slices-volume":
    "bound-1 slice/loaf/0/.16 slice/loaf/.16/.35 slice/slice/.35/.67 slice/slice/.67/.84 slice/board/.84/1",
  "graph-sheet-moves":
    "bound-1 translate/sheet/0/.16 translate/grid/.16/.35 translate/curve/.35/.67 translate/sheet/.67/.84 translate/curve/.84/1",
  "river-boat-vectors":
    "bound-1 cross/boat/0/.12 cross/river/.12/.25 cross/motor/.25/.47 cross/boat/.47/.72 cross/boat/.72/1",
  "paper-fold-mirror":
    "bound-2 unfold/fold/0/.16 unfold/paper/.16/.35 unfold/ink/.35/.67 unfold/fold/.67/.84 unfold/ink/.84/1",
  "dominoes-induction":
    "bound-1 topple/first/0/.16 topple/row/.16/.35 topple/row/.35/.67 topple/row/.67/.84 topple/row/.84/1",
  "garden-paths-tree":
    "bound-2 follow/walker/0/.16 follow/path/.16/.35 follow/path/.35/.67 follow/walker/.67/.84 follow/path/.84/1",
  "sun-shadow-projection":
    "bound-1 project/pole/0/.16 project/sun/.16/.35 project/shadow/.35/.67 project/shadow/.67/.84 project/pole/.84/1",
  "bike-wheel-valve":
    "bound-1 turn/wheel/0/.16 turn/valve/.16/.35 turn/vertical/.35/.67 turn/wheel/.67/.84 turn/horizontal/.84/1",
  "hiking-map":
    "bound-2 climb/direction/0/.16 climb/map/.16/.35 climb/walker/.35/.67 climb/map/.67/.84 climb/hill/.84/1",
  "trail-on-hill":
    "bound-1 follow/mountain/0/.16 follow/trail/.16/.35 follow/peak/.35/.67 follow/trail/.67/.84 follow/peak/.84/1",
  "cart-in-wind": "bound-1 push/cart/0/.16 push/wind/.16/.35 push/cart/.35/.67 push/wind/.67/.84 push/path/.84/1",
  "rubber-grid":
    "bound-1 stretch/grid/0/.16 stretch/patch/.16/.35 stretch/grid/.35/.67 stretch/patch/.67/.84 stretch/grid/.84/1",
  "paddle-wheel":
    "finite-wheel drop/river/0/.16 drop/wheel/.16/.35 drop/wheel/.35/.67 drop/probePoint/.67/.84 drop/axisArrow/.84/1",
  "rain-net": "nothing-moves tilt/ring/0/.16 tilt/rain/.16/.35 tilt/normal/.35/.67 tilt/rain/.67/.84 tilt/ring/.84/1",
  "lock-key-enzyme": "bound-1 fit/key/0/.16 fit/lock/.16/.35 fit/key/.35/.67 fit/lock/.67/.84 fit/lock/.84/1",
  "zipper-dna":
    "bound-1 openStrands/runner/0/.16 openStrands/teeth/.16/.35 openStrands/copy/.35/.67 openStrands/teeth/.67/.84 openStrands/copy/.84/1",
  "card-decks-meiosis":
    "bound-1 deal/decks/0/.16 deal/draw/.16/.35 deal/draw/.35/.67 deal/decks/.67/.84 deal/draw/.84/1",
  "sieve-osmosis":
    "bound-2 diffuse/mesh/0/.16 diffuse/solute/.16/.35 diffuse/water/.35/.67 diffuse/mesh/.67/.84 diffuse/water/.84/1",
  "relay-neuron":
    "bound-1 relay/runners/0/.16 relay/baton/.16/.35 relay/gap/.35/.67 relay/baton/.67/.84 relay/runners/.84/1",
  "trophic-relay-energy":
    "bound-1 transfer/producer/0/.16 transfer/primary/.16/.35 transfer/primary/.35/.67 transfer/producer/.67/.84 transfer/secondary/.84/1",
  "cell-factory":
    "bound-1 transport/office/0/.16 transport/belt/.16/.35 transport/pack/.35/.67 transport/power/.67/.84 transport/gate/.84/1",
  "security-immune":
    "bound-2 recognize/guards/0/.16 recognize/badge/.16/.35 recognize/entry/.35/.67 recognize/guards/.67/.84 recognize/guards/.84/1",
  "car-greenhouse": "bound-1 warm/car/0/.16 warm/sun/.16/.35 warm/heat/.35/.67 warm/car/.67/.84 warm/heat/.84/1",
  "newspaper-pile-strata":
    "bound-1 stack/bottom/0/.16 stack/papers/.16/.35 stack/papers/.35/.67 stack/papers/.67/.84 stack/bottom/.84/1",
  "soup-convection-plates":
    "bound-1 spread/pan/0/.16 spread/current/.16/.35 spread/plates/.35/.67 spread/pan/.67/.84 spread/plates/.84/1",
  "labeled-boxes-variables":
    "bound-2 assign/tag/0/.16 assign/box/.16/.35 assign/tag/.35/.67 assign/box/.67/.84 assign/box/.84/1",
  "light-switches-logic":
    "bound-2 toggle/base/0/.16 toggle/switch/.16/.35 toggle/lamp/.35/.67 toggle/switch/.67/.84 toggle/lamp/.84/1",
  "lockers-hash":
    "bound-1 store/lockers/0/.16 store/key/.16/.35 store/key/.35/.67 store/lockers/.67/.84 store/lockers/.84/1",
  "phone-book-binary":
    "bound-1 search/book/0/.16 search/page/.16/.35 search/page/.35/.67 search/book/.67/.84 search/page/.84/1",
  "recipe-algorithm":
    "bound-2 follow/cook/0/.16 follow/steps/.16/.35 follow/steps/.35/.67 follow/cook/.67/.84 follow/dish/.84/1",
  "restaurant-queue":
    "people-cut-in replayOps/door/0/.29 replayOps/queue/.29/.43 replayOps/counter/.43/.57 replayOps/queue/.57/.67 replayOps/queue/.67/1",
  "road-map-graph":
    "bound-1 route/roads/0/.16 route/marker/.16/.35 route/marker/.35/.67 route/roads/.67/.84 route/marker/.84/1",
  "russian-dolls-recursion":
    "bound-2 unpack/dolls/0/.15 unpack/dolls/.15/.36 unpack/core/.36/.53 unpack/core/.53/.73 unpack/dolls/.73/1",
  "train-cars-linked-list":
    "bound-1 insert/car/0/.12 insert/link/.12/.29 insert/car/.29/.68 insert/link/.68/.85 insert/car/.85/1",
  "circular-flow-pipes":
    "bound-1 circulate/firm/0/.16 circulate/home/.16/.35 circulate/flow/.35/.67 circulate/firm/.67/.84 circulate/flow/.84/1",
  "one-oven-bakery":
    "bound-1 choose/oven/0/.16 choose/loaf/.16/.35 choose/cake/.35/.67 choose/oven/.67/.84 choose/cake/.84/1",
  "rubber-band-elasticity":
    "bound-2 stretch/band/0/.16 stretch/ends/.16/.35 stretch/band/.35/.67 stretch/ends/.67/.84 stretch/band/.84/1",
  "bridge-argument":
    "bound-1 support/support/0/.18 support/support/.18/.38 support/deck/.38/.52 support/support/.52/.83 support/deck/.83/1",
  courtroom:
    "bound-1 weigh/judge/0/.16 weigh/case/.16/.35 weigh/balance/.35/.67 weigh/judge/.67/.84 weigh/balance/.84/1",
  "nested-boxes-classes":
    "bound-1 nest/outer/0/.12 nest/middle/.12/.41 nest/inner/.41/.69 nest/middle/.69/.81 nest/inner/.81/1",
  "drumbeat-meter": "bound-1 beat/drum/0/.1 beat/stick/.1/.3 beat/stick/.3/.6 beat/drum/.6/.8 beat/stick/.8/1",
  "house-argumentative-text":
    "bound-1 build/base/0/.23 build/walls/.23/.45 build/window/.45/.68 build/walls/.68/.78 build/roof/.78/1",
  "river-causes-history":
    "bound-1 merge/tributary/0/.15 merge/tributary/.15/.33 merge/river/.33/.57 merge/river/.57/.72 merge/delta/.72/1",
};
/** Every scene with a five-shot score. */
export const scored: readonly string[] = Object.keys(scripts);
export function score(id: string, variant?: string | null, absorption = false) {
  let row = scripts[id];
  if (id === "energy-stairs" && absorption)
    row =
      "no-climbing absorb/energyAxis/0/.12 absorb/photon/.12/.36 absorb/electron/.36/.69 absorb/energyAxis/.69/.84 absorb/electron/.84/1";
  if (id === "bucket-rate" && variant === "exponential")
    row = row
      .replace("no-negative-level", "capacitor-charge")
      .replace("/tap/", "/reservoir/")
      .replace("/drain/", "/thinPipe/");
  if (id === "water-circuit" && variant && !variant.startsWith("parallel"))
    row = row.replace("addParallel/narrow2", "measureFlow/flowMeter");
  if (id === "balloons-vsepr" && variant && !["H2O", "NH3"].includes(variant))
    row = row.replace("addLonePair/loneBalloon1/0/1", "inflate/balloon1/.84/1");
  if (id === "restaurant-queue") {
    if (variant === "lifo") row = row.replaceAll("/queue/", "/plateStack/").replace("/door/", "/counter/");
    if (variant === "rates") row = row.replaceAll("replayOps/", "rush/").replace("people-cut-in", "random-arrivals");
  }
  if (id === "rain-net") {
    if (variant === "flip") row = row.replaceAll("tilt/", "flip/");
    if (variant === "closed")
      row = "nothing-moves close/ring/0/.16 close/rain/.16/.35 close/box/.35/.67 close/rain/.67/.84 close/box/.84/1";
  }
  if (id === "lock-key-enzyme" && variant === "blocked") row = row.replaceAll("fit/", "inhibitor/");
  if (!row) return;
  const [boundary, ...entries] = row.split(" ");
  return {
    boundary,
    row,
    shots: entries.map((entry): BeatScene => {
      const [action, part, from, to] = entry.split("/");
      return { action, part, from: +from, to: +to, set: [] };
    }),
  };
}
