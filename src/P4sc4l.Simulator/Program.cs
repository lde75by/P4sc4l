using P4sc4l.Core;
using P4sc4l.Simulator;

var configDir = Path.Combine(AppContext.BaseDirectory, "config");
var saveDir = args.Length > 0 ? args[0] : "sim-save";
var settings = JsonFiles.Read<Settings>(Path.Combine(configDir, "settings.json"));
settings.Validate();
var dialogue = JsonFiles.Read<Dialogue>(Path.Combine(configDir, $"dialogue.{settings.DialogueLanguage}.json"));
var game = new SimulatedGame(Path.Combine(saveDir, "game.json"));
var service = new AssignmentService(settings, dialogue, game,
    new JsonStateStore(Path.Combine(saveDir, "assignment.json")), new SystemRandomSource());
game.DispatchDueAlarms();
Offer? offer = null;

Console.WriteLine("P4sc4l v0.1 — standalone simulation, not connected to GTA VI.");
Console.WriteLine("Commands: call | text | category <name> | map <id> | accept | decline | advance <game-min> <real-sec> | alarm <id> | switch | unlock | inbox | status | quit");
while (true)
{
    Console.Write($"{game.Data.Character}> ");
    var line = Console.ReadLine();
    if (line is null) break;
    var parts = line.Split(' ', StringSplitOptions.RemoveEmptyEntries);
    if (parts.Length == 0) continue;
    try
    {
        service.Tick();
        switch (parts[0].ToLowerInvariant())
        {
            case "call": case "text":
                service.Contact(game.Data.Character, parts[0].Equals("call", StringComparison.OrdinalIgnoreCase)
                    ? ContactChannel.Call : ContactChannel.Text);
                offer = null;
                break;
            case "category" when parts.Length == 2:
                offer = null;
                if (service.SelectCategory(game.Data.Character, parts[1]).Count == 0)
                    Console.WriteLine("Category not available.");
                break;
            case "map" when parts.Length == 2:
                offer = service.SelectLocation(game.Data.Character, parts[1]);
                if (offer is null) Console.WriteLine("Invalid or unavailable marker.");
                else Console.WriteLine("Accept or decline the quotation.");
                break;
            case "accept":
                if (offer is null || !service.Accept(game.Data.Character, offer.Id))
                    Console.WriteLine("No assignment purchased.");
                offer = null;
                break;
            case "decline":
                if (offer is not null) service.Decline(game.Data.Character, offer.Id);
                else Console.WriteLine("No unpaid offer to decline. Paid assignments cannot be cancelled.");
                offer = null;
                break;
            case "advance" when parts.Length == 3:
                game.Advance(service, int.Parse(parts[1]), int.Parse(parts[2]));
                break;
            case "alarm" when parts.Length == 2:
                game.RequestAlarm(service, parts[1]);
                break;
            case "switch":
                game.Data.Character = game.Data.Character == Character.Lucia ? Character.Jason : Character.Lucia;
                game.Save();
                break;
            case "unlock":
                game.Data.MissionUnlocked = true;
                game.Save();
                service.Tick();
                break;
            case "inbox":
                foreach (var msg in game.Data.Messages.Values) Console.WriteLine(msg);
                break;
            case "status":
                Console.WriteLine($"State: {service.Status}; cash: {game.Data.Balance:N0}; game minutes: {game.Clock.GameMinutes}; real seconds: {game.Clock.RealSeconds}");
                break;
            case "quit": return;
            default: Console.WriteLine("Unknown or invalid command."); break;
        }
    }
    catch (Exception ex) when (ex is ArgumentException or FormatException or OverflowException)
    {
        Console.WriteLine(ex.Message);
    }
}
