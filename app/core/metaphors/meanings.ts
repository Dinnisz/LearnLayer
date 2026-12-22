// What each launched scene's movement stands for, told to the model with the scene. With only «turn» to go by, a real
// lesson said the transformer's voltage is like the wheel's speed (2026-12-22), when it is the current that is.
export const meanings: Record<string, string> = {
  "bucket-rate":
    "the flows are the rates and the level is the amount accumulated: it rises while more comes in than goes out. What is there at the start is only the first level, never the bucket's capacity",
  "water-circuit":
    "the flow is the current and the pressure difference across a narrowing is its voltage; the flow is not used up on the way, and the branches' flows add up where they meet",
  "two-balls-drop":
    "both balls are at the same height at every instant and land together; the sideways speed changes only how far one goes",
  "duck-doppler":
    "the waves bunch up ahead of the moving source (higher frequency) and spread out behind it (lower); the waves themselves do not travel faster",
  "spring-mass":
    "one full swing there and back is the period, set by the mass and the stiffness and not by how far it was pulled",
  "gears-transformer":
    "a wheel's size (its teeth) is its coil's number of turns, and so its voltage; how fast it turns is the current, NEVER the voltage. The smaller wheel has fewer turns, less voltage and more current",
  "speedometer-odometer":
    "the dial shows the speed at one instant and the counter adds up the distance: the integral of the speed",
  "doubling-jar":
    "each step of the scene is one doubling time and in it the whole colony doubles, instead of growing by the same number; the jar only holds the colony and stands for nothing else",
  "stairs-slope": "the slope is how much a step goes up for how much it goes along: rise over run",
  "dominoes-induction":
    "the first one falling is the base case and each one knocking over the next is the inductive step; both are needed for all to fall",
  "russian-dolls-recursion":
    "each doll opened is a call to the same function on a smaller problem, and the one that does not open is the base case",
  "nested-boxes-classes": "whatever is in the inner box is also in every box around it",
  "particle-box-gas":
    "the hits on the walls are the pressure: a smaller box gets more hits, a hotter gas has faster particles",
  "mountain-pass-activation":
    "the climb is the activation energy and the tunnel is the catalyst's lower route; the catalyst moves neither the start nor the end. The end is NOT level with the start: that difference in height is the enthalpy change, the same by either route",
  "lock-key-enzyme":
    "only a key of the right shape fits the active site, and the lock comes out unchanged and ready for another",
  "trophic-relay-energy":
    "each level passes on only a small part of what it got; what is spilt is the energy lost, mostly as heat",
  "bike-wheel-valve":
    "the valve's height above the centre is the sine of the angle turned and its sideways distance is the cosine",
  "house-argumentative-text":
    "the walls stand on the base and hold up the roof: the arguments rest on the thesis and hold up the conclusion",
  "river-causes-history": "several streams join into one river: no single cause explains the event",
  "newspaper-pile-strata": "each new paper lands on top, so the lower one is older as long as nobody disturbs the pile",
  "balance-scale": "level pans are the equality; doing the same to both sides keeps them level",
  "bridge-argument": "the deck stands only on its supports: the conclusion is only as firm as the premises",
  "full-bus-saturation":
    "a full bus is a saturated solution and whoever stays outside is the solid left undissolved; people still get on and off, as many each way",
  "galton-board":
    "each row of pegs is one trial, left or right; the taller a column, the more likely that number of successes",
  "marble-bag": "a ball taken out stays out, so the next draw is from fewer balls",
};
