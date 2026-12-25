namespace Triage.App;

/// The look of one kind. A panel still on screen for a moment after someone picks another theme keeps the one it was drawn with.
internal static class Worn<T> where T : Skin, new()
{
    static T? last;
    public static T Now => last = Skin.Current as T ?? last ?? new T();
}
