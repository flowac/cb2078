// GLOBAL NAMESPACE (NO module header!)
// Patch 2.51 RTTI rule: native ScriptableSystem::QueueRequest resolves
// "On" + req.GetClassName() in C++. Module-prefixed subclasses silently drop.

public class Edgerunners2078PuppetAttachedRequest extends ScriptableSystemRequest {
  public let puppet: wref<NPCPuppet>;
}

public class Edgerunners2078PuppetDeathRequest extends ScriptableSystemRequest {
  public let puppet: wref<NPCPuppet>;
  public let entityID: EntityID;
}

public class Edgerunners2078KiwiHitRequest extends ScriptableSystemRequest {
  public let puppet: wref<NPCPuppet>;
  public let entityID: EntityID;
}
