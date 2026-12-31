using P4sc4l.Core;

// Dependency-free automated executable. Nonzero exit code means failure.
var tests = new (string Name, Action Run)[]
{
    ("Default ranges and both channels", () => {
        var f = new Fixture();
        Equal("P4sc4l", f.Game.Contact);
        f.Service.Contact(Character.Lucia, ContactChannel.Call);
        Equal(3, f.Game.Categories.Count);
        f.Service.Contact(Character.Jason, ContactChannel.Text);
        Equal(3, f.Game.Categories.Count);
        var offer = f.Select();
        Equal(10000, offer.Fee);
        True(f.Service.Accept(Character.Lucia, offer.Id));
        Equal(30, f.Store.Value.Job!.PreparationMinutes);
        Equal(120, f.Store.Value.Job.DelaySeconds);
        var high = new Fixture(high: true);
        True(high.Buy());
        Equal(15000, high.Store.Value.Job!.Fee);
        Equal(60, high.Store.Value.Job.PreparationMinutes);
        Equal(300, high.Store.Value.Job.DelaySeconds);
    }),
    ("Map filtering and invalid markers", () => {
        var f = new Fixture();
        Equal(1, f.Service.SelectCategory(Character.Lucia, "Bank").Count);
        Equal("bank", f.Game.Markers.Single().Id);
        True(f.Service.SelectLocation(Character.Lucia, "jewel") is null);
        True(f.Service.SelectLocation(Character.Lucia, "invalid") is null);
        Equal(0, f.Service.SelectCategory(Character.Lucia, "Other").Count);
    }),
    ("Decline and insufficient funds", () => {
        var f = new Fixture();
        var offer = f.Select();
        True(f.Service.Decline(Character.Jason, offer.Id));
        Equal(0, f.Game.Payments.Count);
        True(!f.Service.Accept(Character.Jason, offer.Id));
        f.Game.Balance = 9999;
        True(!f.Buy());
        Equal(Phase.Available, f.Service.Status);
        Equal(9999, f.Game.Balance);
    }),
    ("Single shared assignment and no cancellation", () => {
        var f = new Fixture();
        var offer = f.Select();
        True(f.Service.Accept(Character.Lucia, offer.Id));
        True(!f.Service.Decline(Character.Jason, offer.Id));
        True(!f.Service.Accept(Character.Jason, offer.Id));
        Equal(0, f.Service.SelectCategory(Character.Jason, "Bank").Count);
        Equal(1, f.Game.Payments.Count);
        Equal(40000, f.Game.Balance);
    }),
    ("Preparation uses game clock, confirmation once", () => {
        var f = new Fixture(); True(f.Buy());
        f.Advance(29, 600);
        Equal(Phase.Preparing, f.Service.Status);
        Equal(0, f.Game.Messages.Count);
        f.Advance(1, 0);
        Equal(Phase.Armed, f.Service.Status);
        Equal(Fixture.Dialog.Ready, f.Game.Messages.Values.Single());
        f.Restart();
        Equal(1, f.Game.Messages.Count);
    }),
    ("Single-use location-only delay and cooldown", () => {
        var f = new Fixture(); True(f.Buy()); f.Advance(30, 0);
        f.Advance(1000, 1000); // Armed assignment never expires.
        Equal(Phase.Armed, f.Service.Status);
        Equal(0, f.Service.OnAlarmRequested("jewel", Guid.NewGuid()));
        var id = Guid.NewGuid();
        Equal(120, f.Service.OnAlarmRequested("bank", id));
        Equal(0, f.Service.OnAlarmRequested("bank", Guid.NewGuid()));
        f.Advance(999, 119);
        Equal(Phase.EffectActive, f.Service.Status);
        Equal(1, f.Service.OnAlarmRequested("bank", id));
        f.Advance(0, 1);
        Equal(Phase.Cooldown, f.Service.Status);
        f.Advance(299, 1000);
        Equal(Phase.Cooldown, f.Service.Status);
        Equal(0, f.Service.OnAlarmRequested("bank", Guid.NewGuid()));
        f.Advance(1, 0);
        Equal(Phase.Available, f.Service.Status);
        True(f.Buy());
    }),
    ("Save/reload across every paid phase", () => {
        var f = new Fixture(); True(f.Buy()); f.Restart();
        Equal(Phase.Preparing, f.Service.Status);
        f.Advance(30, 0); f.Restart();
        Equal(Phase.Armed, f.Service.Status);
        var id = Guid.NewGuid();
        Equal(120, f.Service.OnAlarmRequested("bank", id));
        f.Advance(0, 30); f.Restart();
        Equal(90, f.Service.OnAlarmRequested("bank", id));
        f.Advance(0, 90); f.Restart();
        Equal(Phase.Cooldown, f.Service.Status);
        f.Advance(300, 0); Equal(Phase.Available, f.Service.Status);
        Equal(1, f.Game.Payments.Count);
    }),
    ("Recover pending payment without double charge", () => {
        var f = new Fixture();
        var id = Guid.NewGuid();
        f.Game.TryCharge(id, 10000);
        f.Store.Save(new State { Phase = Phase.PaymentPending, Job = new(id, "bank", 10000, 30, 120), Deadline = 30 });
        f.Restart();
        Equal(Phase.Preparing, f.Service.Status);
        Equal(40000, f.Game.Balance);
    }),
    ("Optional mission unlock", () => {
        var f = new Fixture(settings: new Settings { UnlockMode = "Mission" });
        True(f.Game.Contact is null);
        Equal(0, f.Service.SelectCategory(Character.Lucia, "Bank").Count);
        f.Game.IsMissionUnlocked = true;
        f.Service.Tick();
        Equal("P4sc4l", f.Game.Contact);
        True(f.Buy());
    }),
    ("Reject cooldown below minimum", () => {
        try { new Settings { CooldownGameMinutes = 299 }.Validate(); }
        catch (InvalidDataException) { return; }
        throw new Exception("Expected validation failure.");
    }),
    ("JSON save round trip", () => {
        var dir = Path.Combine(Path.GetTempPath(), Guid.NewGuid().ToString());
        try {
            var store = new JsonStateStore(Path.Combine(dir, "save.json"));
            var state = new State { Phase = Phase.Armed, Job = new(Guid.NewGuid(), "bank", 10000, 30, 120) };
            store.Save(state);
            Equal(state, store.Load());
        }
        finally { if (Directory.Exists(dir)) Directory.Delete(dir, true); }
    })
};
var failed = 0;
foreach (var test in tests)
{
    try { test.Run(); Console.WriteLine($"PASS {test.Name}"); }
    catch (Exception ex) { failed++; Console.Error.WriteLine($"FAIL {test.Name}: {ex.Message}"); }
}
Console.WriteLine($"{tests.Length - failed}/{tests.Length} passed");
return failed == 0 ? 0 : 1;

static void True(bool value) { if (!value) throw new Exception("Expected true."); }
static void Equal<T>(T expected, T actual)
{
    if (!EqualityComparer<T>.Default.Equals(expected, actual))
        throw new Exception($"Expected {expected}; got {actual}.");
}

sealed class Fixture
{
    public static readonly Dialogue Dialog = new("Choose", "{fee} {currency}", "Accepted",
        "I hacked the comms network. it should take some time until they figure it out",
        "Busy", "Cooldown", "Insufficient", "Declined");
    public FakeGame Game { get; } = new();
    public MemoryStore Store { get; } = new();
    private readonly Settings settings;
    private readonly bool high;
    public AssignmentService Service { get; private set; }
    public Fixture(bool high = false, Settings? settings = null)
    {
        this.high = high; this.settings = settings ?? new();
        Service = new(this.settings, Dialog, Game, Store, new EdgeRandom(high));
    }
    public void Restart() => Service = new(settings, Dialog, Game, Store, new EdgeRandom(high));
    public Offer Select()
    {
        Service.Contact(Character.Lucia, ContactChannel.Call);
        Service.SelectCategory(Character.Lucia, "Bank");
        return Service.SelectLocation(Character.Lucia, "bank")!;
    }
    public bool Buy() => Service.Accept(Character.Lucia, Select().Id);
    public void Advance(long game, long real)
    {
        Game.Clock = new(Game.Clock.GameMinutes + game, Game.Clock.RealSeconds + real);
        Service.Tick();
    }
}
sealed class EdgeRandom(bool high) : IRandomSource
{
    public int Inclusive(int min, int max) => high ? max : min;
}
sealed class MemoryStore : IStateStore
{
    public State Value { get; private set; } = new();
    public State Load() => Value;
    public void Save(State state) => Value = state;
}
sealed class FakeGame : IGameAdapter
{
    public GameClock Clock { get; set; } = new(0, 0);
    public bool IsMissionUnlocked { get; set; }
    public int Balance { get; set; } = 50000;
    public string? Contact { get; private set; }
    public IReadOnlyList<string> Categories { get; private set; } = [];
    public IReadOnlyList<Location> Markers { get; private set; } = [];
    public IReadOnlyList<Location> Locations { get; } =
        [new("bank", "Bank", "Bank", 0, 0), new("jewel", "HighEndJeweler", "Jewel", 1, 1)];
    public Dictionary<Guid, int> Payments { get; } = new();
    public Dictionary<Guid, string> Messages { get; } = new();
    public void RegisterContact(string name) => Contact = name;
    public void ShowDialogue(Character character, string message) {}
    public void ShowCategories(Character character, IReadOnlyList<string> categories) => Categories = categories;
    public void ShowMap(Character character, IReadOnlyList<Location> markers) => Markers = markers;
    public ChargeResult TryCharge(Guid id, int amount)
    {
        if (Payments.ContainsKey(id)) return ChargeResult.Paid;
        if (Balance < amount) return ChargeResult.InsufficientFunds;
        Balance -= amount; Payments[id] = amount; return ChargeResult.Paid;
    }
    public void SendTextOnce(Guid id, string contact, string message) => Messages.TryAdd(id, message);
}
