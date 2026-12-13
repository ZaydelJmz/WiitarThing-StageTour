using System;
using System.Collections.Generic;

namespace WiitarThing.Holders
{
    public abstract class Holder
    {
        public System.Collections.Concurrent.ConcurrentDictionary<string, float> Values { get; protected set; }
        protected readonly object mappingLock = new object();
        protected Dictionary<string, string> mappings = new Dictionary<string, string>();
        public Dictionary<string, string> Mappings
        {
            get { lock (mappingLock) return new Dictionary<string, string>(mappings); }
        }
        public System.Collections.Concurrent.ConcurrentDictionary<string, bool> Flags { get; protected set; }
        public float RumbleAmount { get; protected set; }

        public void SetValue(string name, bool value)
        {
            SetValue(name, value ? 1.0f : 0.0f);
        }

        public void SetValue(string name, float value)
        {
            lock (mappingLock)
            {
                if (mappings.ContainsKey(name))
                    Values[name] = Math.Abs(value);
            }
        }

        public void SetMapping(string name, string mapping)
        {
            lock (mappingLock) mappings[name] = mapping;
        }

        public void ClearMapping(string name)
        {
            lock (mappingLock) mappings.Remove(name);
        }

        public void ClearAllMappings()
        {
            lock (mappingLock) mappings.Clear();
        }

        public void ClearAllValues()
        {
            lock (mappingLock) Values.Clear();
        }

        public bool GetFlag(string name)
        {
            return Flags.TryGetValue(name, out var value) && value;
        }

        public abstract void Update();
        public abstract void Close();
        public abstract void AddMapping(NintrollerLib.ControllerType controller);
    }
}
