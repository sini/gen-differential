# THE ORACLES — the anti-vacuity machinery, shipped as library surface rather than as this
# repository's private test helpers.
#
# ★★ A HARNESS THAT CANNOT BE SHOWN TO FAIL IS INDISTINGUISHABLE FROM `true`. Every function here
# exists because some green is reachable without asserting anything, and each names the specific
# way. They ship on the public surface because a CONSUMER's run is where the vacuity will
# actually appear: a library that keeps its own teeth private hands out the harness and keeps the
# reason it is trustworthy.
{ compare, diff }:
let
  refuse = what: why: throw "gen-differential: ${what} — ${why}";

  # A reading that is evidence of change. Two functions built by the same source are never equal, so a
  # function in a reading would count as movement whatever was perturbed; a reading that holds one is
  # refused, naming its place. A refused reading is a comparable answer and passes. The judgement stands
  # outside `diff.probe`: inside its `tryEval` this refusal would itself become a reading.
  #
  # Nix cannot tell that a value contains itself, or that two places hold one object, and following
  # either overflows the stack or the memory past `tryEval`. So the reading is judged level by level:
  # the levels bound its depth, and the next level is counted before it is built. A place is looked up
  # only for a refusal, so an accepted reading carries no paths.
  maxDepth = 1000;
  maxPositions = 1000000;

  # `==` reads two derivations by their output path alone, so no other attribute of one is evidence,
  # and one that contains itself has no end.
  isPackage = v: v.type or null == "derivation" && v ? outPath;
  childrenOf = v: if isPackage v then [ v.outPath ] else builtins.attrValues v;
  keysOf =
    v:
    if builtins.isAttrs v then
      if isPackage v then [ "outPath" ] else builtins.attrNames v
    else if builtins.isList v then
      builtins.genList (i: i) (builtins.length v)
    else
      [ ];
  isContainer = v: builtins.isAttrs v || builtins.isList v;

  # The path of the first value satisfying `pred` exactly `depth` levels down, in key and index order.
  placeAt =
    pred: depth: v:
    if depth == 0 then
      if pred v then [ ] else null
    else
      builtins.foldl' (
        found: k:
        if found != null then
          found
        else
          let
            below = placeAt pred (depth - 1) (if builtins.isList v then builtins.elemAt v k else v.${k});
          in
          if below == null then null else [ k ] ++ below
      ) null (keysOf v);

  comparable =
    place: value:
    let
      reading = diff.probe value;
      root = reading.forced;
      endless =
        what: depth:
        let
          found = placeAt isContainer depth root;
          shown = if depth < 4 then depth else 4;
        in
        refuse place "the reading ${what}, below ${builtins.toJSON (builtins.genList (builtins.elemAt found) shown)}; observe the part of the data that matters instead";
      judge =
        depth: seen: level:
        let
          lists = builtins.filter builtins.isList level;
          sets = map childrenOf (builtins.filter builtins.isAttrs level);
          # Past the limit no further children are listed.
          count = builtins.foldl' (n: l: if n > maxPositions then n else n + builtins.length l);
          total = count (count seen lists) sets;
        in
        if builtins.any builtins.isFunction level then
          refuse place "the reading holds a function at ${
            builtins.toJSON (placeAt builtins.isFunction depth root)
          }; functions have no equality, so nothing shows whether it changed: observe data instead, for example the function's result at chosen arguments"
        else if lists == [ ] && sets == [ ] then
          true
        else if depth == maxDepth then
          endless "is nested deeper than ${toString maxDepth} levels or contains itself" depth
        else if total > maxPositions then
          endless "holds more than ${toString maxPositions} positions, counting a shared part at each of its places" depth
        else
          judge (depth + 1) total (builtins.concatLists (lists ++ sets));
    in
    if reading ? forced then builtins.seq (judge 0 1 [ root ]) reading else reading;

  # ── THE COVERAGE FLOOR ───────────────────────────────────────────────────────────────────────
  #
  # ★ THREE OF FOUR. The instrument this library replaces held its coverage as four gate keys. The
  # fourth — that a REAL, domain-shaped tree flattens identically through both grammars — is not
  # met here and is not weakened: it is a property of a domain suite, and this library's fixtures
  # are synthetic and pure by ruling. A green here does NOT discharge that fourth key; it is met
  # when an instantiation with a real suite supplies it. Naming the three rather than calling the
  # floor complete is the difference between a deferral and a silent shortfall.
  floorKeys = [
    "all-identical"
    "both-evaluated"
    "teeth-mutation-diverges"
  ];

  floor =
    { run, teeth }:
    let
      anti = c: if c.comparison == "throws" then c.bothRefused == true else c.bothEvaluated == true;
      keys = {
        # Every cell's observable agrees with its reference, or diverges exactly as ruled.
        "all-identical" = builtins.all (c: c.unregistered == [ ] && c.missing == [ ]) run.allClaims;
        # THE ANTI-VACUITY KEY: both stacks genuinely produced something. Two arms that agree
        # through a shared refusal have not been shown to agree about anything else.
        "both-evaluated" = run.allClaims != [ ] && builtins.all anti run.allClaims;
        # THE TEETH: perturbing an input moves the compared observable. Without it a comparison can
        # be measuring a constant.
        "teeth-mutation-diverges" = teeth;
      };
    in
    keys
    // {
      met = builtins.all (k: keys.${k} == true) floorKeys;
    };

  # ── THE TEETH ────────────────────────────────────────────────────────────────────────────────
  #
  # Perturb the fixture, evaluate through ONE arm, and require the compared observable to move. The
  # probe reading is used rather than the parity walk, because the question is "did this change?"
  # and two refusals are an unchanged answer to it — where for a parity question they are not an
  # answer at all.
  mutationTeeth =
    {
      arm,
      fixture,
      observableName,
      perturb,
    }:
    if !(builtins.isFunction perturb) then
      refuse "teeth.perturb" "the teeth perturb a fixture, so `perturb` maps a fixture to a fixture"
    else
      let
        observable = fixture.observables.${observableName};
        base = observable (compare.run arm fixture);
        mutated = observable (compare.run arm (perturb fixture));
        place = side: "mutationTeeth: arm `${arm.name}', observable `${observableName}', ${side}";
        baseReading = comparable (place "base") base;
        mutatedReading = comparable (place "mutated") mutated;
      in
      {
        inherit observableName;
        arm = arm.name;
        # Both are judged before they are compared, so a difference found first hides no function.
        moved = builtins.seq baseReading (builtins.seq mutatedReading (baseReading != mutatedReading));
        inherit baseReading mutatedReading;
      };

  # ── EVERY DECLARED INPUT HAS A CONSUMING CELL ────────────────────────────────────────────────
  #
  # ★ A DISTINCT VACUITY FROM THE FLOOR'S ANTI-VACUITY KEY, WHICH IS WHY THE FLOOR DOES NOT ALREADY
  # COVER IT. `both-evaluated` catches two arms agreeing through a shared refusal. This catches a
  # declared input NO CELL READS AT ALL — a run can pass every anti-vacuity key while every
  # fixture ignores the corpus it declares. Measured in a frozen apparatus in this project: a
  # corpus was passed into `specialArgs` and zero tests consumed it, so a full green was a genuine
  # no-regression signal for the harness and said nothing whatever about the corpus.
  #
  # The demonstration is by PERTURBATION rather than by a reachability reading: an input is consumed
  # when moving it moves a cell. A syntactic "is it mentioned" check would pass for a mention that
  # nothing forces.
  inputConsumption =
    {
      inputs,
      perturb,
      cells,
    }:
    if !(builtins.isAttrs inputs) || inputs == { } then
      refuse "inputConsumption.inputs" "there is nothing to demonstrate consumption of"
    else
      let
        # Every cell of a run is judged before any is compared: a cell only one run returns, or one
        # after a cell that already moved, is evidence too.
        readings =
          side: c:
          let
            read = builtins.mapAttrs (cell: comparable "inputConsumption: ${side}, cell `${cell}'") c;
          in
          builtins.seq (builtins.all (r: builtins.seq r true) (builtins.attrValues read)) read;
        baseline = readings "baseline" (cells inputs);
        check =
          name:
          let
            alt = readings "input `${name}' perturbed" (
              cells (inputs // { ${name} = perturb name inputs.${name}; })
            );
            names = builtins.seq baseline (builtins.attrNames (baseline // alt));
            movedCells = builtins.filter (
              k: !((baseline ? ${k}) && (alt ? ${k}) && baseline.${k} == alt.${k})
            ) names;
          in
          {
            inherit name;
            moved = movedCells;
            consumed = movedCells != [ ];
          };
        perInput = map check (builtins.attrNames inputs);
      in
      {
        inherit perInput;
        consumed = map (r: r.name) (builtins.filter (r: r.consumed) perInput);
        unconsumed = map (r: r.name) (builtins.filter (r: !r.consumed) perInput);
        total = builtins.all (r: r.consumed) perInput;
      };

  # ── TWO OR MORE DISTINCT SUBJECTS ────────────────────────────────────────────────────────────
  #
  # ★ THE DEFECT THIS GUARDS IS THE ONE THIS LIBRARY EXISTS TO FIX, ONE LEVEL DOWN. A harness
  # parameterized against exactly one substrate is indistinguishable from one hard-coded to it —
  # and so is a run carrying exactly one subject, or two whose seams are the same. The seam is
  # the field that decides it, which is why it carries a name: two subjects sharing a seam name are
  # one instantiation counted twice.
  distinctSubjects =
    subjects:
    let
      seams = map (s: s.seam.name) subjects;
      unique = builtins.attrNames (
        builtins.listToAttrs (
          map (n: {
            name = n;
            value = true;
          }) seams
        )
      );
      count = builtins.length subjects;
    in
    {
      inherit count seams;
      distinctSeams = builtins.length unique;
      claims = map (s: s.claim) subjects;
      ok = count >= 2 && builtins.length unique == count;
    };

  # ── A RED NAMES ITS CONJUNCT ─────────────────────────────────────────────────────────────────
  #
  # The readable form of a claim, taken from the claim ALONE. The discharge test for the separability
  # obligation is that two reds seeded on opposite sides are distinguishable from this output — not
  # by an operator who already knows which was seeded.
  explain =
    c:
    "${
      if c.green then "green" else "RED"
    }: ${c.claim} | arms ${c.arms} (${c.referenceArm} vs ${c.candidateArm}) | ${c.comparison}/${c.assertion} at observable ${c.observableName}"
    + (if c.rung == null then "" else " | rung ${builtins.toString c.rung}")
    + (
      if c.firstDivergence == null then
        ""
      else
        " | first divergence at ${diff.showPath c.firstDivergence.path}: reference=${builtins.toJSON c.firstDivergence.aValue} candidate=${builtins.toJSON c.firstDivergence.bValue}"
    )
    + (
      if c.registered == [ ] || c.unregistered == [ ] then
        ""
      else
        " | first unregistered divergence at ${diff.showPath (builtins.head c.unregistered).path}"
    )
    + (
      if c.missing == [ ] then
        ""
      else
        " | ${builtins.toString (builtins.length c.missing)} register entries UNSATISFIED"
    );
in
{
  inherit
    floorKeys
    floor
    mutationTeeth
    inputConsumption
    distinctSubjects
    explain
    ;
}
