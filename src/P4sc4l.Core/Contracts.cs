using System.Text.Json;
using System.Text.Json.Serialization;

namespace P4sc4l.Core;

public enum Phase { Available, Quoted, PaymentPending, Preparing, Armed, EffectActive, Cooldown }
public enum Character { Lucia, Jason }
public enum ContactChannel { Call, Text }
public enum ChargeResult { Paid, InsufficientFunds }
public sealed record Location(string Id, string Category, string Name, double X, double Y);
public sealed record GameClock(long GameMinutes, long RealSeconds);
public sealed record Offer(Guid Id, string LocationId, int Fee);
public sealed record Assignment(Guid Id, string LocationId, int Fee, int PreparationMinutes, int DelaySeconds);
public sealed record State
{
    public Phase Phase { get; init; }
    public Assignment? Job { get; init; }
    public long Deadline { get; init; }
    public Guid? AlarmEventId { get; init; }
    public bool ReadyMessagePending { get; init; }
}

public sealed record Settings
{
    public string ContactName { get; init; } = "P4sc4l";
    public string Currency { get; init; } = "BuckMe";
    public int MinFee { get; init; } = 10000;
    public int MaxFee { get; init; } = 15000;
    public int MinPreparationGameMinutes { get; init; } = 30;
    public int MaxPreparationGameMinutes { get; init; } = 60;
    public int MinDelayRealSeconds { get; init; } = 120;
    public int MaxDelayRealSeconds { get; init; } = 300;
    public int CooldownGameMinutes { get; init; } = 300;
    public string[] EligibleCategories { get; init; } = ["Bank", "Payday", "HighEndJeweler"];
    public string UnlockMode { get; init; } = "Immediate";
    public string DialogueLanguage { get; init; } = "en";

    public void Validate()
    {
        static void Range(int min, int max)
        {
            if (min <= 0 || max < min || max == int.MaxValue)
                throw new InvalidDataException("Invalid positive integer range.");
        }
        Range(MinFee, MaxFee);
        Range(MinPreparationGameMinutes, MaxPreparationGameMinutes);
        Range(MinDelayRealSeconds, MaxDelayRealSeconds);
        if (CooldownGameMinutes < 300 || EligibleCategories is null ||
            EligibleCategories.Length == 0 || EligibleCategories.Any(string.IsNullOrWhiteSpace) ||
            EligibleCategories.Distinct().Count() != EligibleCategories.Length ||
            string.IsNullOrWhiteSpace(ContactName) || string.IsNullOrWhiteSpace(Currency) ||
            UnlockMode is not ("Immediate" or "Mission") ||
            string.IsNullOrWhiteSpace(DialogueLanguage) ||
            !DialogueLanguage.All(c => char.IsAsciiLetterOrDigit(c) || c == '-'))
            throw new InvalidDataException("Invalid settings; cooldown must be at least 300 game minutes.");
    }
}

public sealed record Dialogue(string Greeting, string Quote, string Accepted, string Ready,
    string Busy, string Cooldown, string InsufficientFunds, string Declined)
{
    public string FormatQuote(int fee, string currency) =>
        Quote.Replace("{fee}", fee.ToString("N0", System.Globalization.CultureInfo.InvariantCulture))
             .Replace("{currency}", currency);
}

// All integrations concern fictional game state only. No game memory or external systems are accessed.
public interface IGameAdapter
{
    GameClock Clock { get; }
    bool IsMissionUnlocked { get; }
    IReadOnlyList<Location> Locations { get; }
    void RegisterContact(string name);
    void ShowDialogue(Character character, string message);
    void ShowCategories(Character character, IReadOnlyList<string> categories);
    void ShowMap(Character character, IReadOnlyList<Location> markers);
    ChargeResult TryCharge(Guid transactionId, int amount);
    // Adapter must deduplicate by ID across saves to make recovery safe.
    void SendTextOnce(Guid messageId, string contact, string message);
}

public interface IStateStore
{
    State Load();
    void Save(State state);
}

public interface IRandomSource { int Inclusive(int min, int max); }
public sealed class SystemRandomSource : IRandomSource
{
    public int Inclusive(int min, int max) => Random.Shared.Next(min, checked(max + 1));
}

public static class JsonFiles
{
    private static readonly JsonSerializerOptions Options = new(JsonSerializerDefaults.Web)
    {
        WriteIndented = true,
        Converters = { new JsonStringEnumConverter() }
    };

    public static T Read<T>(string path) =>
        JsonSerializer.Deserialize<T>(File.ReadAllText(path), Options)
        ?? throw new InvalidDataException($"Invalid JSON in {path}");

    // Write then rename on the same volume; never overwrite a save with partial JSON.
    public static void Write<T>(string path, T value)
    {
        var full = Path.GetFullPath(path);
        Directory.CreateDirectory(Path.GetDirectoryName(full)!);
        var temp = full + ".tmp";
        File.WriteAllText(temp, JsonSerializer.Serialize(value, Options));
        File.Move(temp, full, overwrite: true);
    }
}

public sealed class JsonStateStore(string path) : IStateStore
{
    public State Load() => File.Exists(path) ? JsonFiles.Read<State>(path) : new State();
    public void Save(State state) => JsonFiles.Write(path, state);
}
