using P4sc4l.Core;

namespace P4sc4l.Simulator;

public sealed record SimAlarm(Guid Id, string LocationId, long DueRealSeconds);
public sealed record SimSave
{
    public long GameMinutes { get; set; }
    public long RealSeconds { get; set; }
    public int Balance { get; set; } = 50000;
    public Character Character { get; set; } = Character.Lucia;
    public bool MissionUnlocked { get; set; }
    public Dictionary<Guid, int> Payments { get; init; } = new();
    public Dictionary<Guid, string> Messages { get; init; } = new();
    public List<SimAlarm> Alarms { get; init; } = new();
}

public sealed class SimulatedGame(string path) : IGameAdapter
{
    public SimSave Data { get; } = File.Exists(path) ? JsonFiles.Read<SimSave>(path) : new();
    public GameClock Clock => new(Data.GameMinutes, Data.RealSeconds);
    public bool IsMissionUnlocked => Data.MissionUnlocked;
    // Synthetic markers only; these are not actual game or real-world locations.
    public IReadOnlyList<Location> Locations { get; } = new Location[]
    {
        new("bank-a", "Bank", "Demo Bank North", 2, 1),
        new("bank-b", "Bank", "Demo Bank South", 6, 4),
        new("payday-a", "Payday", "Demo Payday East", 7, 2),
        new("payday-b", "Payday", "Demo Payday West", 1, 4),
        new("jewel-a", "HighEndJeweler", "Demo Jeweler Central", 4, 2),
        new("jewel-b", "HighEndJeweler", "Demo Jeweler North", 5, 0)
    };
    public void Save() => JsonFiles.Write(path, Data);
    public void RegisterContact(string name) => Console.WriteLine($"Phone contact available: {name}");
    public void ShowDialogue(Character character, string message) => Console.WriteLine($"[{character}] {message}");
    public void ShowCategories(Character character, IReadOnlyList<string> categories) =>
        Console.WriteLine("Categories: " + string.Join(", ", categories));
    public void ShowMap(Character character, IReadOnlyList<Location> markers)
    {
        // Console grid is a placeholder for a future interactive native map.
        Console.WriteLine("Synthetic map (choose marker ID):");
        for (var y = 0; y < 5; y++)
        {
            for (var x = 0; x < 9; x++)
                Console.Write(markers.Any(m => m.X == x && m.Y == y) ? " X " : " . ");
            Console.WriteLine();
        }
        foreach (var m in markers) Console.WriteLine($"({m.X},{m.Y}) {m.Id}: {m.Name}");
    }
    public ChargeResult TryCharge(Guid transactionId, int amount)
    {
        if (Data.Payments.ContainsKey(transactionId)) return ChargeResult.Paid;
        if (Data.Balance < amount) return ChargeResult.InsufficientFunds;
        Data.Balance -= amount;
        Data.Payments[transactionId] = amount;
        Save();
        Console.WriteLine($"BuckMe: paid {amount:N0} (balance {Data.Balance:N0})");
        return ChargeResult.Paid;
    }
    public void SendTextOnce(Guid id, string contact, string message)
    {
        if (Data.Messages.ContainsKey(id)) return;
        Data.Messages[id] = $"{contact}: {message}";
        Save();
        Console.WriteLine("[Incoming text] " + Data.Messages[id]);
    }

    public void RequestAlarm(AssignmentService service, string locationId)
    {
        if (!Locations.Any(l => l.Id == locationId)) throw new ArgumentException("Unknown demo location.");
        var eventId = Guid.NewGuid();
        var extra = service.OnAlarmRequested(locationId, eventId);
        Data.Alarms.Add(new(eventId, locationId, checked(Clock.RealSeconds + extra)));
        Save();
        Console.WriteLine(extra == 0 ? "Normal alarm requested." : "Alarm request pending.");
        DispatchDueAlarms();
    }

    public void DispatchDueAlarms()
    {
        foreach (var alarm in Data.Alarms.Where(x => x.DueRealSeconds <= Clock.RealSeconds).ToArray())
        {
            Console.WriteLine($"[Simulation] Standard alarm raised at {alarm.LocationId}.");
            Data.Alarms.Remove(alarm);
        }
        Save();
    }

    public void Advance(AssignmentService service, int gameMinutes, int realSeconds)
    {
        if (gameMinutes < 0 || realSeconds < 0) throw new ArgumentException("Clock cannot go backwards.");
        Data.GameMinutes = checked(Data.GameMinutes + gameMinutes);
        Data.RealSeconds = checked(Data.RealSeconds + realSeconds);
        Save();
        service.Tick();
        DispatchDueAlarms();
    }
}
