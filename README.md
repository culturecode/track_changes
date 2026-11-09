# Track Changes

Requires Rails 7.1 or later.

## Installation

Migration
```ruby
class CreateTrackChangesTables < ActiveRecord::Migration
  def change
    create_table :track_changes_snapshots do |t|
      t.references :record, :polymorphic => true
      t.text :state
      t.timestamps
    end

    create_table :track_changes_diffs do |t|
      t.references :record, :polymorphic => true
      t.text :from
      t.text :to
      t.string :action
      t.string :changes_by
      t.timestamps
    end
  end
end
```

## Configuration

```ruby
TrackChanges::Configuration.cascade_destroy = false # Controls whether tracked changes are deleted when the record is deleted. Can be set to false if an audit trail of destroyed records is desired. Default: true
TrackChanges::Configuration.serialize = false # Controls whether tracked changes are serialized as YAML before being written to the database. Can be set to false if the `state`, `from`, and `to` columns are JSON datatype instead of text. Default: true
```

## Usage

```ruby
class Person < ActiveRecord::Base
  tracks_changes # may also pass an options hash
end
```

```ruby
Person.snapshot_all # Initialize snapshots for existing records so the next time the record is saved a diff can be generated.
Person.tracked_change(status: "approved", assigned_to: "user_123") # Returns a list of diffs where specific attributes changed to the specified values.
```

### Options
By default all model attributes are tracked, except the primary_key, usually ```id```, ```created_at```, and ```updated_at```.

- ```:only``` accepts a field name or array of field names to track instead of the default fields
- ```:except``` accepts a field name or array of field names to ignore
- ```:methods``` accepts a field name or array of field names to track in addition to the default fields
- ```:track_timestamps``` accepts a boolean, enabling or disabling tracking of ```created_at``` and ```updated_at```
- ```:track_primary_key``` accepts a boolean, enabling or disabling tracking of the model's primary key
- ```:track_locking_column``` accepts a boolean, enabling or disabling tracking of the model's locking column


### Attribution
Changes can be attributed to a particular source. The source is saved as a string
in the ```:changes_by column``` of the record. If given an instance of ActiveRecord::Base,
the record's id will be used.

```ruby
# Model-level attribution
person.track_changes_by = 'Joe Changems'
person.save

# Block-level attribution
TrackChanges.with_changes_attributed_to 'Joe Changems' do
  person.save
end

# Controller-level attribution
class MyController < ApplicationController
  attribute_changes_to :current_user
end
```

Block and controller attribution belong to the current thread, so concurrent requests on a
multi-threaded server each record their own. Threads started inside a block do not see its
attribution.

On a fiber-based server such as Falcon, set `config.active_support.isolation_level = :fiber`
so that each fiber has its own attribution. With the default `:thread` isolation, fibers on
the same thread share it, and blocks that overlap in two fibers restore each other's values
out of order. That can leave one fiber's attribution in place on the thread after both
blocks end, where the thread's next request records it.

A process-wide default is recorded when neither the record nor a block sets an
attribution. Set it once at boot, for example in an initializer:

```ruby
TrackChanges.default_attribution = 'System'
```

A block attributed to `nil` records no attribution, even when a default is set.
