namespace OpsekHardening.Domain;

/// <summary>
/// The user dismissed the UAC prompt. Screens show it as an inline message,
/// never as an error dialog: declining elevation is a valid choice.
/// </summary>
public sealed class ElevationCancelledException : Exception
{
    public ElevationCancelledException()
        : base("The administrator prompt was cancelled.")
    {
    }
}
