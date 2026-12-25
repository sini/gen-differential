# A FUNCTION IS NOT EVIDENCE OF CHANGE. Two functions built by the same source are never equal, so an
# oracle that compared them would call every input consumed and every no-op a mutation. The oracles
# refuse such a reading; the messages are on the error plane, `../tests-error.nix`.
{ genDifferential, ... }:
let
  gd = genDifferential;
  inherit (import ./_function-readings.nix { inherit genDifferential; }) teeth consumption package;

  # The answer, or `refused` where asking for it is refused.
  answer =
    v:
    let
      r = builtins.tryEval (builtins.deepSeq v v);
    in
    if r.success then r.value else "refused";
  moved = base: mutated: answer (teeth base mutated).moved;
  shared = x: x;
in
{
  flake.tests.function-readings = {
    # ── DATA IS ANSWERED ──
    test-control-plain-readings-are-answered = {
      expr = {
        noOp = moved { a = [ 1 ]; } { a = [ 1 ]; };
        changed = moved { a = [ 1 ]; } { a = [ 2 ]; };
        bothRefuse = moved (throw "left") (throw "right");
        oneRefuses = moved (throw "left") 1;
        consumed = answer (consumption (_: { })).consumed;
        unconsumed = answer (consumption (_: { })).unconsumed;
      };
      expected = {
        noOp = false;
        changed = true;
        bothRefuse = false;
        oneRefuses = true;
        consumed = [ "live" ];
        unconsumed = [ "dead" ];
      };
    };
    # The remedy: the function's result at a chosen argument is data.
    test-control-an-applied-function-is-answered = {
      expr =
        let
          at = f: { r = f 3; };
        in
        {
          same = moved (at (x: x + 1)) (at (x: x + 1));
          changed = moved (at (x: x + 1)) (at (x: x + 2));
        };
      expected = {
        same = false;
        changed = true;
      };
    };
    # A cell only one run returns is still movement when it is data.
    test-control-an-added-data-cell-is-movement = {
      expr = answer (consumption (i: if i.dead == 0 then { } else { b = 1; })).consumed;
      expected = [
        "dead"
        "live"
      ];
    };
    # A package is read by its output path, whatever functions it carries.
    test-control-a-package-is-answered = {
      expr = {
        same = moved [ (package "a") ] [ (package "a") ];
        changed = moved [ (package "a") ] [ (package "b") ];
      };
      expected = {
        same = false;
        changed = true;
      };
    };

    # ── A FUNCTION IS REFUSED ──
    test-teeth-refuse-a-reading-that-holds-a-function = {
      expr = {
        rebuilt = moved { cb = x: x; } { cb = x: x; };
        shared = moved { cb = shared; } { cb = shared; };
        callable = moved { __functor = _: x: x; } { __functor = _: x: x; };
        builtin = moved [ builtins.head ] [ builtins.head ];
        afterAChange =
          moved
            {
              a = 1;
              z = [ shared ];
            }
            {
              a = 2;
              z = [ shared ];
            };
        asAnOutputPath =
          moved
            {
              type = "derivation";
              outPath = shared;
            }
            {
              type = "derivation";
              outPath = shared;
            };
        # Without the type `==` reads every attribute, so the output path hides nothing.
        besideAnUntypedOutputPath =
          moved
            {
              outPath = "a";
              f = x: x;
            }
            {
              outPath = "a";
              f = x: x;
            };
        baseOnly = moved shared 1;
        mutatedOnly = moved 1 shared;
        besideARefusal = moved (throw "left") shared;
        # A refusal anywhere in a reading makes the whole reading refused, so it holds no function.
        withinARefusal = moved {
          a = throw "inside";
          f = shared;
        } { a = 1; };
      };
      expected = {
        rebuilt = "refused";
        shared = "refused";
        callable = "refused";
        builtin = "refused";
        afterAChange = "refused";
        asAnOutputPath = "refused";
        besideAnUntypedOutputPath = "refused";
        baseOnly = "refused";
        mutatedOnly = "refused";
        besideARefusal = "refused";
        withinARefusal = true;
      };
    };
    test-consumption-refuses-a-reading-that-holds-a-function = {
      expr = builtins.mapAttrs (_: extra: answer (consumption extra).total) {
        rebuilt = _: { g.h = x: x; };
        shared = _: { g.h = shared; };
        nested = _: { z = [ { cb = shared; } ]; };
        addedCell = i: if i.dead == 0 then { } else { b = shared; };
        removedCell = i: if i.dead == 0 then { f = shared; } else { };
      };
      expected = {
        rebuilt = "refused";
        shared = "refused";
        nested = "refused";
        addedCell = "refused";
        removedCell = "refused";
      };
    };
    # A function could stand at any depth, so a reading without an end is refused, catchably.
    test-a-reading-without-an-end-is-refused =
      let
        loop = {
          a = 1;
          self = loop;
        };
        nest = n: builtins.foldl' (v: _: { up = v; }) 0 (builtins.genList (i: i) n);
      in
      {
        expr = {
          contained = moved loop loop;
          besideAChange = moved loop 1;
          inACell =
            answer
              (consumption (_: {
                z = loop;
              })).total;
          levels1000 = moved (nest 1000) (nest 1000);
          levels1001 = moved (nest 1001) (nest 1001);
          # Twenty-four levels, each holding the one below it twice.
          sharedParts =
            let
              v = builtins.foldl' (v: _: {
                a = v;
                b = v;
              }) 0 (builtins.genList (i: i) 24);
            in
            moved v v;
        };
        expected = {
          contained = "refused";
          besideAChange = "refused";
          inACell = "refused";
          levels1000 = false;
          levels1001 = "refused";
          sharedParts = "refused";
        };
      };
    # The floor's teeth key cannot be earned by one.
    test-the-floor-is-not-met-by-a-function = {
      expr =
        answer
          (gd.oracles.floor {
            run.allClaims = [
              {
                comparison = "value";
                bothEvaluated = true;
                unregistered = [ ];
                missing = [ ];
              }
            ];
            teeth = (teeth { cb = x: x; } { cb = x: x; }).moved;
          }).met;
      expected = "refused";
    };
  };
}
