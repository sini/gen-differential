# READINGS THAT HOLD A FUNCTION, for the value plane (`function-readings.nix`) and the refusals'
# messages (`../tests-error.nix`). An arm here evaluates a fixture to its one module, so a pair of
# readings is written as two values.
{ genDifferential }:
let
  gd = genDifferential;
  arm = gd.mkArm {
    name = "literal";
    vocab = { };
    eval = request: builtins.head request.modules;
  };
  fixtureOf =
    v:
    gd.mkFixture {
      modules = _: [ v ];
      observables.v = r: r;
      comparison = "value";
    };
in
{
  teeth =
    base: mutated:
    gd.oracles.mutationTeeth {
      inherit arm;
      fixture = fixtureOf base;
      observableName = "v";
      perturb = _: fixtureOf mutated;
    };

  # Two inputs, of which the cells read `live`; `extra` adds cells over the inputs.
  consumption =
    extra:
    gd.oracles.inputConsumption {
      inputs = {
        dead = 0;
        live = 0;
      };
      perturb = _: v: v + 1;
      cells = i: { a = i.live; } // extra i;
    };

  # A package as nixpkgs builds one: it contains itself, and carries functions.
  package =
    name:
    let
      self =
        builtins.derivation {
          inherit name;
          system = "x";
          builder = "/b";
        }
        // {
          all = [ self ];
          out = self;
          override = x: x;
        };
    in
    self;
}
