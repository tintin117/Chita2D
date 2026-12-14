// C# access to hun0fx effects (Godot 4.3+ .NET). The effects themselves are GDScript (HunFXEffect);
// this file only wraps them so C# code gets typed calls instead of Call("...") strings.
//
//   var fx = HunFX.Spawn("Hit_01_Fire", GetTree().CurrentScene, new Transform3D(Basis.Identity, hitPoint));
//   fx.HueShift = 120f;
//   fx.Finished += () => GD.Print("done");
//   await HunFX.Warmup(new[] { "Hit_01_Fire", "Slash_fire" }, this, GetViewport().GetCamera3D());
//
// Delete the csharp/ folder if your project has no C#: nothing else depends on it.
using System;
using System.Collections.Generic;
using System.Threading.Tasks;
using Godot;

namespace Hun0FX
{
    public static class HunFX
    {
        static GDScript _script;
        static GDScript Script => _script ??= GD.Load<GDScript>("res://addons/hun0fx/hunfx_effect.gd");

        /// <summary>Instance (or reuse from the pool) an effect by catalog id under <paramref name="parent"/>. Plays immediately.</summary>
        public static HunFXEffectRef Spawn(string id, Node parent, Transform3D at)
        {
            var node = Script.Call("spawn", id, parent, at).AsGodotObject() as Node3D;
            return node == null ? null : new HunFXEffectRef(node);
        }

        public static HunFXEffectRef Spawn(string id, Node parent) => Spawn(id, parent, Transform3D.Identity);

        /// <summary>Load these effect scenes now so Spawn() never reads from disk during play.</summary>
        public static void PreloadEffects(IEnumerable<string> ids)
        {
            var arr = new Godot.Collections.Array();
            foreach (var id in ids) arr.Add(id);
            Script.Call("preload_effects", arr);
        }

        /// <summary>Compile the shaders of these effects before they are first seen; the instances go to the pool.</summary>
        public static async Task Warmup(IEnumerable<string> ids, Node parent, Camera3D camera = null, int frames = 3)
        {
            var at = Transform3D.Identity;
            if (camera != null) at = new Transform3D(Basis.Identity, camera.GlobalTransform * new Vector3(0, 0, -4));
            var made = new List<Node3D>();
            foreach (var id in ids)
            {
                var fx = Spawn(id, parent, at);
                if (fx == null) continue;
                foreach (var c in fx.Node.FindChildren("*", "GPUParticles3D", true, false))
                    ((GpuParticles3D)c).Emitting = true;
                made.Add(fx.Node);
            }
            for (int i = 0; i < frames; i++)
                await parent.ToSignal(parent.GetTree(), SceneTree.SignalName.ProcessFrame);
            foreach (var n in made)
                if (GodotObject.IsInstanceValid(n)) n.Call("_release");
        }

        /// <summary>Free every pooled instance (e.g. when leaving a level).</summary>
        public static void ClearPool() => Script.Call("clear_pool");
    }

    /// <summary>Typed handle on a HunFXEffect node. The node frees or pools itself when a one-shot finishes.</summary>
    public sealed class HunFXEffectRef
    {
        public Node3D Node { get; }
        readonly Dictionary<Action, Callable> _handlers = new();
        public HunFXEffectRef(Node3D node) { Node = node; }

        public bool IsValid => GodotObject.IsInstanceValid(Node);
        public string EffectId => (string)Node.Get("effect_id");
        /// <summary>Seconds; -1 = loops until Stop().</summary>
        public float Duration => (float)Node.Get("duration");
        public float Tempo { get => (float)Node.Get("tempo"); set => Node.Set("tempo", value); }
        public float Intensity { get => (float)Node.Get("intensity"); set => Node.Set("intensity", value); }
        /// <summary>Hue rotation in degrees.</summary>
        public float HueShift { get => (float)Node.Get("hue_shift"); set => Node.Set("hue_shift", value); }
        public float Saturation { get => (float)Node.Get("saturation"); set => Node.Set("saturation", value); }
        public bool AutoFree { get => (bool)Node.Get("auto_free"); set => Node.Set("auto_free", value); }
        public Transform3D GlobalTransform { get => Node.GlobalTransform; set => Node.GlobalTransform = value; }

        public void Play() => Node.Call("play");
        /// <summary>Stop emitting; live particles finish, then Finished fires. <paramref name="clear"/> removes them at once (projectile on contact).</summary>
        public void Stop(bool clear = false) => Node.Call("stop", clear);
        public bool IsPlaying() => (bool)Node.Call("is_playing");
        /// <summary>Hide a layer by catalog layer name ("Sparks_A") or role ("sparks").</summary>
        public void SetLayerVisible(string layerOrRole, bool visible) => Node.Call("set_layer_visible", layerOrRole, visible);

        /// <summary>Raised once when a one-shot finishes (connections are dropped when the node is pooled).</summary>
        public event Action Finished
        {
            add
            {
                var c = Callable.From(value);
                _handlers[value] = c;
                Node.Connect("finished", c, (uint)GodotObject.ConnectFlags.OneShot);
            }
            remove
            {
                if (_handlers.Remove(value, out var c) && Node.IsConnected("finished", c)) Node.Disconnect("finished", c);
            }
        }
    }
}
