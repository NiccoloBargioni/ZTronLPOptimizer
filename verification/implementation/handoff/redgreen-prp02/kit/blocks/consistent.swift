        // Every row has now been looked at with the bounds of this height of the trail, so a
        // queue that `mark()` saved at this height holds nothing an undo would have to bring
        // back.
        if savedQueues.last?.height == trail.count { savedQueues.removeLast() }
        return .consistent
